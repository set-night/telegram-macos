import CLoomHost
import Foundation
import LoomCore

extension Gradient {
    private var direction: (x: Double, y: Double) {
        let turn = (angle - 90) * .pi / 180
        return (cos(turn), sin(turn))
    }

    private func span(_ rect: CGRect) -> Double { max(0.001, abs(direction.x) * Double(rect.width) + abs(direction.y) * Double(rect.height)) }

    private func place(_ p: CGPoint, in area: CGRect) -> Double {
        (Double(p.x - area.midX) * direction.x + Double(p.y - area.midY) * direction.y) / span(area) + 0.5
    }

    private func ink(_ at: Double) -> Ink {
        guard var low = stops.first else { return .clear }
        for stop in stops {
            if stop.at >= at { return stop.at > low.at ? low.ink.mixed(stop.ink, max(0, min(1, (at - low.at) / (stop.at - low.at)))) : stop.ink }
            low = stop
        }
        return low.ink
    }

    func ink(at p: CGPoint, in area: CGRect) -> Ink { ink(place(p, in: area)) }

    func cut(from area: CGRect, to part: CGRect) -> Gradient {
        let middle = place(CGPoint(x: part.midX, y: part.midY), in: area), half = span(part) / span(area) / 2
        let low = middle - half, high = middle + half
        var cut: [(at: Double, ink: Ink)] = [(at: 0, ink: ink(low))]
        for stop in stops where stop.at > low && stop.at < high { cut.append((at: (stop.at - low) / (high - low), ink: stop.ink)) }
        cut.append((at: 1, ink: ink(high)))
        return Gradient(stops: cut, angle: angle)
    }

    func map(_ change: (Ink) -> Ink) -> Gradient {
        var changed = self
        changed.stops = stops.map { (at: $0.at, ink: change($0.ink)) }
        return changed
    }

    var unwound: Gradient { conic == nil ? self : Gradient(stops: stops, angle: 90) }
}

final class Stencil {
    private let solid: Ink
    private let gradient: Gradient?
    private let area: CGRect

    init(_ ink: Ink, _ gradient: Gradient?, over area: CGRect) {
        self.gradient = gradient
        self.area = area
        solid = gradient?.ink(at: CGPoint(x: area.midX, y: area.midY), in: area) ?? ink
    }

    func tint(_ ink: Ink) -> Ink { solid.faded(ink.a) }

    func ink(at p: CGPoint) -> Ink { gradient?.ink(at: p, in: area) ?? solid }

    func gradient(_ ink: Ink?, _ own: Gradient?, over part: CGRect) -> Gradient? {
        if let own { return own.map(tint) }
        guard let ink else { return nil }
        return gradient?.cut(from: area, to: part).map { $0.faded(ink.a) }
    }

    func pour(_ weight: Double, over part: CGRect?) -> Ink {
        guard let part, let shown = gradient(Ink(0, 0, 0, weight), nil, over: part) else { return solid.faded(weight) }
        loom_gradient(Float(shown.angle))
        for stop in shown.stops { loom_gradient_stop(Float(stop.at), stop.ink.packed) }
        return solid.faded(weight)
    }
}

final class Mask {
    private let area: CGRect
    private let single: Bool
    private let paint: (Stencil) -> Void

    init(_ area: CGRect, single: Bool = true, _ paint: @escaping (Stencil) -> Void) {
        self.area = area
        self.single = single
        self.paint = paint
    }

    func isCovered(by box: CGRect, slack: CGFloat) -> Bool {
        box.minX - slack <= area.minX && box.minY - slack <= area.minY && box.maxX + slack >= area.maxX && box.maxY + slack >= area.maxY
    }

    func isFramed(by box: CGRect, _ content: VectorContent, _ node: VectorNode) -> Bool {
        guard isCovered(by: box, slack: 0.5 + max(area.width, area.height) * 0.02) else { return false }
        var parts = 0
        content.steps(node) { verb, _ in if verb == .move { parts += 1 } }
        return parts > 1
    }

    func shows(_ c: Canvas, _ rect: CGRect, _ radii: Radii, _ ink: Ink?, _ gradient: Gradient?) -> Bool {
        guard gradient?.radial == nil, c.t.isStraight || gradient == nil && abs(c.t.b) < 1e-9 && abs(c.t.c) < 1e-9 else { return false }
        let part = c.t.bounds(rect), covers = isCovered(by: part, slack: 0.5)
        let solid = c.alpha >= 1 && (ink?.a ?? 1) >= 1 && gradient?.stops.contains { $0.ink.a < 1 } != true
        guard radii.isZero, solid || single else { return false }
        if !covers { loom_clip_push(Float(part.minX), Float(part.minY), Float(part.width), Float(part.height)) }
        paint(Stencil((ink ?? .clear).faded(c.alpha), gradient?.map { $0.faded(c.alpha) }, over: part))
        if !covers { loom_clip_pop() }
        return true
    }
}

extension Canvas {
    var isPlain: Bool { !slants && mask == nil && stencil == nil && shading == nil }
}

extension Painter {
    enum Cut {
        case nothing
        case round(CGRect, Radii)
        case shape(Mask)
    }

    func cut(_ e: Element, _ c: Canvas, _ bounds: CGRect, _ visible: Area) -> Cut {
        let value = e.style.mask, fields = value.fields
        func shape(single: Bool = true, _ paint: @escaping (Canvas) -> Void) -> Cut {
            var plain = c
            (plain.alpha, plain.mask) = (1, nil)
            return .shape(Mask(c.t.bounds(bounds), single: single) { stencil in
                var canvas = plain
                canvas.stencil = stencil
                paint(canvas)
            })
        }
        switch value.asString ?? fields?["value"]?.asString {
        case "circle":
            let side = min(bounds.width, bounds.height)
            return .round(bounds.insetBy(dx: (bounds.width - side) / 2, dy: (bounds.height - side) / 2), Radii(Double(side) / 2))
        case "capsule": return .round(bounds, Radii(Double(min(bounds.width, bounds.height)) / 2))
        case "content":
            guard let content = e.children.first(where: { $0.style.maskContent && !$0.style.hidden }) else { return .nothing }
            if let plate = plate(content) { return .round(plate.rect, plate.radii) }
            let pictures = pictures(content)
            guard pictures > 0 else { return .nothing }
            return shape(single: pictures == 1) { self.draw(content, self.look(content), $0, visible) }
        case "shimmer", "pending", "thinking": return .nothing
        default: break
        }
        guard let fields else { return .nothing }
        if let data = fields["path"]?.asString, !data.isEmpty { return path(data, fields).map { shape($0) } ?? .nothing }
        guard let name = fields["image"]?.asString, images.picture(name) == nil, images.art(name) != nil else { return .nothing }
        let mode = fields["slice"]?.asString == nil ? "fit" : "stretch"
        return shape { self.draw(name, $0, bounds, Radii(), mode: mode, current: Ink(1, 1, 1), tint: nil) }
    }

    func glassMask(_ e: Element, _ rect: CGRect) -> (path: GlassPath, name: String)? {
        guard let name = e.style.mask.fields?["image"]?.asString, case let .vector(vector, icon)? = images.art(name),
              icon.plate == nil, icon.flip != true, icon.mirror != true else { return nil }
        let content = vector.content, size = images.size(name) ?? vector.size
        guard content.nodes.count == 1, let node = content.nodes.first, !node.group, node.clip < 0, !node.fill.isNone, node.stroke.isNone, !node.evenOdd else { return nil }
        let placed = Self.placed(size, in: rect, mode: "fit")
        let place = content.affine(node.transform).then(Affine(content.fit(placed.size))).then(.translation(Double(placed.minX), Double(placed.minY)))
        return GlassPath(content, node, at: place).map { ($0, name) }
    }

    private func path(_ data: String, _ fields: [String: Value]) -> ((Canvas) -> Void)? {
        guard fields["outline"].map({ $0 == .null }) ?? true, let content = images.path(data)?.content,
              let node = content.nodes.first(where: { !$0.group && $0.verbCount > 0 }), let box = content.box(node) else { return nil }
        let stroke = max(0, fields["stroke"]?.asDouble ?? 0), evenOdd = fields["fillRule"]?.asString == "evenOdd"
        let caps: [String: UInt32] = ["round": 1, "square": 2], joins: [String: UInt32] = ["round": 1, "bevel": 2]
        let cap = caps[fields["cap"]?.asString ?? ""] ?? 0, join = joins[fields["join"]?.asString ?? ""] ?? 0
        return { c in
            if c.slants {
                guard stroke > 0 else { return c.paint(content.contours(node, on: c.t).map(\.points), Ink(0, 0, 0), evenOdd: evenOdd) }
                return c.stroke(content.contours(node, on: Affine(), scale: c.t.stretch), Nib(width: stroke, cap: Int(cap), join: Int(join), scale: c.t.stretch), Ink(0, 0, 0))
            }
            loom_path_begin()
            c.trace(content, node)
            let edge = CGFloat(stroke / 2), ink = c.stencil?.pour(1, over: c.t.bounds(box.insetBy(dx: -edge, dy: -edge))) ?? .clear
            if stroke > 0 { loom_path_stroke(ink.packed, Float(stroke * c.t.magnitude), cap, join) } else { loom_path_fill(ink.packed, evenOdd) }
        }
    }

    private func pictures(_ root: Element) -> Int {
        var count = 0, shapes = 0
        root.forEachDescendant {
            let look = self.look($0)
            if look.draws { count += 1 } else if case .none = look.surface {} else { shapes += 1 }
        }
        return count > 0 ? count + shapes : 0
    }

    func plate(_ root: Element) -> (rect: CGRect, radii: Radii)? {
        var found: [(rect: CGRect, radii: Radii)] = []
        func fits(_ e: Element, _ look: Look, _ origin: CGPoint) -> Bool {
            var origin = origin
            if !e.kind.isTransparent {
                let s = e.style
                guard s.scale == 1, s.scaleX == 1, s.scaleY == 1, s.rotation == 0, look.opacity > 0.999, s.mask == .null, !look.draws, !e.kind.isScroll else { return false }
                origin = CGPoint(x: origin.x + e.frame.minX + s.offsetX, y: origin.y + e.frame.minY + s.offsetY)
                switch look.surface {
                case .none: break
                case .custom: return false
                case let .plain(ink, border, _):
                    guard border == 0, let ink, ink.a > 0.999 else { return false }
                    found.append((CGRect(origin: origin, size: e.frame.size), look.radii(e, e.frame.size)))
                }
            }
            var all = true
            forEachShown(e) { child, look in
                all = fits(child, look, origin)
                return all && found.count < 2
            }
            return all
        }
        return fits(root, look(root), .zero) && found.count == 1 ? found[0] : nil
    }
}
