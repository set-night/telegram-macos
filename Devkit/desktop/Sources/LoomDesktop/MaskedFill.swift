import CLoomHost
import Foundation
import LoomCore

final class Shading {
    private let stops: [(at: Double, ink: Ink)]
    private let across: (x: Double, y: Double)
    private let middle: Double
    private let span: Double

    init?(_ gradient: Gradient, _ bounds: CGRect, on t: Affine) {
        guard gradient.radial == nil, bounds.width > 0, bounds.height > 0, t.magnitude > 0 else { return nil }
        let angle = (gradient.angle - 90) * .pi / 180, own = (x: cos(angle), y: sin(angle))
        let origin = t.apply(0, 0), tip = t.apply(own.x, own.y), length = hypot(tip.x - origin.x, tip.y - origin.y)
        guard length > 0 else { return nil }
        let across = (x: (tip.x - origin.x) / length, y: (tip.y - origin.y) / length)
        let centre = t.apply(Double(bounds.midX), Double(bounds.midY))
        stops = gradient.stops
        self.across = across
        middle = centre.x * across.x + centre.y * across.y
        span = (abs(own.x) * Double(bounds.width) + abs(own.y) * Double(bounds.height)) * length
    }

    init?(from start: Spot, to end: Spot, _ stops: [(at: Double, ink: Ink)], on t: Affine) {
        let way = end - start, size = t.a * t.d - t.b * t.c, length = Contour.dot(way, way)
        guard length > 0, abs(size) > 1e-12 else { return nil }
        let own = Spot(t.d * way.x - t.b * way.y, t.a * way.y - t.c * way.x) / (size * length), steepness = Contour.length(own)
        self.stops = stops
        across = (own.x / steepness, own.y / steepness)
        span = 1 / steepness
        middle = Contour.dot(t.at(start), own) / steepness + span / 2
    }

    func gradient(over box: Area, alpha: Double) -> Gradient? {
        let reach = abs(across.x) * box.width + abs(across.y) * box.height
        guard reach > 0, reach.isFinite else { return nil }
        let centre = (box.left + box.right) / 2 * across.x + (box.top + box.bottom) / 2 * across.y
        return Gradient(stops: stops.map { ((middle + ($0.at - 0.5) * span - centre) / reach + 0.5, $0.ink.faded(alpha)) },
                        angle: atan2(across.y, across.x) * 180 / .pi + 90)
    }
}

extension Canvas {
    func shade(_ box: Area, _ mask: Ink) {
        guard let gradient = shading?.gradient(over: box, alpha: mask.a * alpha) else { return }
        loom_gradient(Float(gradient.angle))
        for stop in gradient.stops { loom_gradient_stop(Float(stop.at), stop.ink.packed) }
    }

    func shade(_ content: VectorContent, _ node: VectorNode, stroke: Value = .null, width: Double = 0, through placed: Affine? = nil, _ mask: Ink) {
        guard shading != nil else { return }
        let placed = placed ?? t
        var box = Area.nowhere
        content.steps(node, stroke: stroke) { verb, points in
            guard verb != .close else { return }
            for i in 0..<points.count {
                let p = placed.apply(points[i].x, points[i].y)
                box = Area(left: min(box.left, p.x), top: min(box.top, p.y), right: max(box.right, p.x), bottom: max(box.bottom, p.y))
            }
        }
        let edge = width * t.magnitude / 2
        shade(Area(left: box.left - edge, top: box.top - edge, right: box.right + edge, bottom: box.bottom + edge), mask)
    }

    func fillShaded(_ rect: CGRect, _ radii: Radii, _ ink: Ink?, border: Double, borderInk: Ink) {
        guard rect.width > 0, rect.height > 0, alpha > 0 else { return }
        if let ink, ink.a > 0 {
            outline(rect, radii)
            shade(t.area(rect), ink)
            loom_path_fill(0, false)
        }
        guard border > 0, borderInk.a > 0 else { return }
        let half = CGFloat(border / 2)
        outline(rect.insetBy(dx: half, dy: half), radii.map { max(0, $0 - border / 2) })
        shade(t.area(rect), borderInk)
        loom_path_stroke(0, Float(border * t.magnitude), 0, 0)
    }
}

extension Painter {
    func masked(_ e: Element, _ canvas: Canvas, _ visible: Area) -> Bool {
        guard let fill = maskedFill(e, on: canvas) else { return false }
        guard fill.canvas.alpha > 0.001 else { return true }
        var window = fill.canvas
        window.t = Affine()
        window.clipping(fill.area.rect, Radii()) { clipped in
            var inner = clipped
            inner.t = canvas.t
            draw(fill.mask, look(fill.mask), inner, visible)
        }
        return true
    }

    func maskedFill(_ e: Element, on canvas: Canvas) -> (mask: Element, canvas: Canvas, area: Area)? {
        let children = e.children.filter { !$0.style.hidden && !$0.style.maskContent }
        guard children.count == 1, let fill = children.first, let mask = e.children.first(where: { $0.style.maskContent }), !mask.style.hidden,
              isPlainFill(fill), drawsOnlyShapes(mask) else { return nil }
        let shown = animated(fill), pose = shown.map { $0.turn.pose($0.frame) } ?? pose(fill), t = pose.then(canvas.t)
        let bounds = CGRect(origin: .zero, size: shown?.frame.size ?? fill.frame.size)
        let gradient = Self.gradient(fill.style.gradient, bounds, palette, shown: shown) ?? (shown?.fill ?? self.fill(fill)).ink.map { Gradient(stops: [(0, $0), (1, $0)], angle: 180) }
        guard let gradient, pose.isStraight, let shading = canvas.slant == nil ? Shading(gradient, bounds, on: t) : Shading.across(gradient, bounds, on: t) else { return nil }
        if gradient.stops.contains(where: { $0.ink.a < 1 }) {
            var shapes: [Area] = []
            collectShapes(mask, canvas.t, &shapes)
            guard gradient.stops.count == 2, !Self.overlap(shapes) else { return nil }
        }
        var inner = canvas
        inner.shading = shading
        inner.alpha *= shown?.opacity ?? Double(fill.style.opacity)
        dim(fill, &inner)
        return (mask, inner, t.area(bounds))
    }

    private func isPlainFill(_ e: Element) -> Bool {
        let s = e.style
        return e.kind == .rect && e.children.isEmpty && s.pathData.isEmpty && s.cornerRadius == 0 && s.corners == .null && s.borderWidth == 0 && hasPlainEdges(s) && s.gradient.fields?["type"]?.asString != "conic" && s.blend.isEmpty
            && presses.current(e, at: time) == nil
    }

    private func drawsOnlyShapes(_ e: Element) -> Bool {
        guard e.kind.isTransparent || !look(e).draws, !e.kind.isScroll, e.style.gradient == .null, hasPlainEdges(e.style) else { return false }
        return e.children.allSatisfy { $0.style.hidden || drawsOnlyShapes($0) }
    }

    private func hasPlainEdges(_ s: ElementStyle) -> Bool {
        s.backdrop == .null && s.mask == .null && s.shadow == 0 && s.shadowStyle == .null && s.borderSides == .null && s.shader == .null
    }

    private func collectShapes(_ e: Element, _ outer: Affine, _ shapes: inout [Area]) {
        guard !e.style.hidden else { return }
        let s = e.style, bounds = CGRect(origin: .zero, size: e.frame.size), t = e.kind.isTransparent ? outer : pose(e).then(outer)
        if !e.kind.isTransparent {
            var box = bounds
            if !s.pathData.isEmpty {
                if s.contentMode == "original", let content = images.path(s.pathData)?.content, let node = content.nodes.first(where: { !$0.group && $0.verbCount > 0 }) { box = content.box(node) ?? bounds }
                box = box.insetBy(dx: -s.borderWidth / 2, dy: -s.borderWidth / 2)
            }
            if fill(e).ink != nil { shapes.append(t.area(box)) }
            if s.borderWidth > 0 { shapes.append(t.area(box)) }
        }
        func collectChildren(_ t: Affine) { for child in e.children { collectShapes(child, t, &shapes) } }
        guard let copies = look(e).copies else { return collectChildren(t) }
        var canvas = Canvas()
        canvas.t = t
        copies.forEach(in: bounds.size, on: canvas) { copy, _ in collectChildren(copy.t) }
    }

    private static let mostTranslucentShapes = 64

    private static func overlap(_ shapes: [Area]) -> Bool {
        guard shapes.count <= mostTranslucentShapes else { return true }
        return shapes.indices.contains { i in
            shapes[..<i].contains { min($0.right, shapes[i].right) - max($0.left, shapes[i].left) > 0.01 && min($0.bottom, shapes[i].bottom) - max($0.top, shapes[i].top) > 0.01 }
        }
    }
}
