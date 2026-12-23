import CLoomHost
import Foundation
import LoomCore

struct Shading {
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
        let shown = e.children.filter { !$0.style.hidden && !$0.style.maskContent }
        guard shown.count == 1, let fill = shown.first, fill.kind == .rect, fill.children.isEmpty, fill.style.pathData.isEmpty, fill.style.cornerRadius == 0,
              let mask = e.children.first(where: { $0.style.maskContent }), !mask.style.hidden, drawsOnlyShapes(mask) else { return false }
        let look = look(fill), bounds = CGRect(origin: .zero, size: fill.frame.size)
        let gradient = Self.gradient(fill.style.gradient, bounds, palette)
            ?? palette.ink(fill.style.background ?? fill.style.foreground).map { Gradient(stops: [(0, $0), (1, $0)], angle: 180) }
        guard let gradient, let shading = Shading(gradient, bounds, on: pose(fill).then(canvas.t)) else { return false }
        canvas.clipping(CGRect(origin: .zero, size: fill.frame.size).offsetBy(dx: fill.frame.minX, dy: fill.frame.minY), Radii()) { inner in
            var inner = inner
            inner.shading = shading
            inner.alpha *= look.opacity
            draw(mask, self.look(mask), inner, visible)
        }
        return true
    }

    private func drawsOnlyShapes(_ e: Element) -> Bool {
        let s = e.style
        guard e.kind.isTransparent || !look(e).draws, !e.kind.isScroll, s.gradient == .null, s.backdrop == .null, s.mask == .null, s.shadow == 0, s.shadowStyle == .null, s.borderSides == .null else { return false }
        return e.children.allSatisfy { $0.style.hidden || drawsOnlyShapes($0) }
    }
}
