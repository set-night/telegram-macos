import CLoomHost
import Foundation
import LoomCore
import LoomGeometry

typealias Spot = SIMD2<Double>

final class Slant {
    typealias Corners = (pose: Affine, rect: CGRect, radii: Radii)

    let hull: [Spot]?
    let corners: Corners?

    init(hull: [Spot]? = nil, corners: Corners? = nil) {
        self.hull = hull
        self.corners = corners
    }
}

struct Contour {
    static let tolerance = 0.05

    var points: [Spot]
    var closed: Bool

    static func arc(_ center: Spot, _ radius: Double, from start: Double, by angle: Double, scale: Double) -> [Spot] {
        guard radius > 0 else { return [center] }
        let step = 2 * acos(max(0, 1 - tolerance / (radius * scale))), count = Int(max(2, min(256, (abs(angle) / step).rounded(.up))))
        return (0...count).map { i in
            let a = start + angle * Double(i) / Double(count)
            return center + Spot(cos(a), sin(a)) * radius
        }
    }

    static func rectangle(_ r: CGRect, _ radii: Radii, scale: Double) -> [Spot] {
        let area = Area(r)
        var points: [Spot] = []
        func round(_ x: Double, _ y: Double, _ radius: Double, _ start: Double) {
            points += arc(Spot(x, y), radius, from: start, by: .pi / 2, scale: scale)
        }
        round(area.right - radii.tr, area.top + radii.tr, radii.tr, -.pi / 2)
        round(area.right - radii.br, area.bottom - radii.br, radii.br, 0)
        round(area.left + radii.bl, area.bottom - radii.bl, radii.bl, .pi / 2)
        round(area.left + radii.tl, area.top + radii.tl, radii.tl, .pi)
        points.insert(points.removeLast(), at: 0)
        return points
    }

    static func curve(_ a: Spot, _ b: Spot, _ c: Spot, _ d: Spot, scale: Double) -> [Spot] {
        let first: Spot = a - b - b + c, second: Spot = b - c - c + d
        let bend = max(length(first), length(second)) * scale, count = Int(max(1, min(256, (0.75 * bend / tolerance).squareRoot().rounded(.up))))
        return (1...count).map { i in
            let t = Double(i) / Double(count), u = 1 - t
            let near: Spot = (a * u + b * (3 * t)) * (u * u)
            let far: Spot = (c * (3 * u) + d * t) * (t * t)
            return i == count ? d : near + far
        }
    }

    static func cut(_ shape: [Spot], by clip: [Spot]) -> [Spot] {
        guard clip.count > 2 else { return [] }
        var result = shape
        for (a, b) in zip(clip, clip.dropFirst() + clip.prefix(1)) where a != b {
            let old = result, way = b - a
            guard var last = old.last else { return [] }
            func side(_ p: Spot) -> Double { cross(way, p - a) }
            var before = side(last)
            result = []
            for p in old {
                let now = side(p)
                if (now >= 0) != (before >= 0) { result.append(last + (p - last) * (before / (before - now))) }
                if now >= 0 { result.append(p) }
                (last, before) = (p, now)
            }
        }
        return result
    }

    static func length(_ v: Spot) -> Double { hypot(v.x, v.y) }
    static func cross(_ a: Spot, _ b: Spot) -> Double { a.x * b.y - a.y * b.x }
    static func dot(_ a: Spot, _ b: Spot) -> Double { a.x * b.x + a.y * b.y }
}

struct Nib {
    private static let mostDashes = 20_000.0
    private static let miterLimit = 4.0

    var width: Double
    var cap = 0
    var join = 0
    var dash: [Double] = []
    var scale = 1.0

    private var half: Double { width / 2 }

    func shapes(_ contour: Contour) -> [[Spot]] {
        var points: [Spot] = []
        for p in contour.points where points.last.map({ Contour.length(p - $0) > 1e-9 }) ?? true { points.append(p) }
        if contour.closed, points.count > 1, Contour.length(points[0] - points[points.count - 1]) <= 1e-9 { points.removeLast() }
        guard width > 0, let first = points.first else { return [] }
        guard points.count > 1 else {
            switch cap {
            case 1: return [Contour.arc(first, half, from: 0, by: 2 * .pi, scale: scale)]
            case 2: return [bar(first - Spot(half, 0), first + Spot(half, 0), Spot(1, 0))]
            default: return []
            }
        }
        guard !dash.isEmpty else { return line(points, closed: contour.closed) }
        return dashes(contour.closed ? points + [first] : points).flatMap { line($0, closed: false) }
    }

    private func dashes(_ points: [Spot]) -> [[Spot]] {
        let once = dash.map { max(0.01, $0) }, pattern = once.count % 2 == 1 ? once + once : once
        let whole = zip(points, points.dropFirst()).reduce(0) { $0 + Contour.length($1.1 - $1.0) }
        guard whole / pattern.reduce(0, +) * Double(pattern.count) < Self.mostDashes else { return [points] }
        var out: [[Spot]] = [], piece = [points[0]], i = 0, left = pattern[0], isOn = true
        for (a, b) in zip(points, points.dropFirst()) {
            let way = b - a, length = Contour.length(way)
            var at = 0.0
            while length - at > left {
                at += left
                let p = a + way * (at / length)
                if isOn {
                    out.append(piece + [p])
                    piece = []
                } else {
                    piece = [p]
                }
                isOn.toggle()
                i = (i + 1) % pattern.count
                left = pattern[i]
            }
            left -= length - at
            if isOn, length - at > 1e-9 { piece.append(b) }
        }
        return isOn && piece.count > 1 ? out + [piece] : out
    }

    private func line(_ points: [Spot], closed: Bool) -> [[Spot]] {
        let n = points.count, count = closed ? n : n - 1
        let steps = (0..<count).map { points[($0 + 1) % n] - points[$0] }, lengths = steps.map(Contour.length)
        guard lengths.allSatisfy({ $0 > 0 }) else { return [] }
        let ways = zip(steps, lengths).map { $0 / $1 }
        func side(_ way: Spot) -> Spot { Spot(-way.y, way.x) * half }
        func isSmooth(_ i: Int) -> Bool {
            let angle = abs(atan2(Contour.cross(ways[i], ways[i + 1]), Contour.dot(ways[i], ways[i + 1])))
            return angle < 0.3 && half * tan(angle / 2) <= min(lengths[i], lengths[i + 1]) / 2
        }
        var shapes: [[Spot]] = [], right = [points[0] - side(ways[0])], left = [points[0] + side(ways[0])]
        for i in 0..<count {
            let p = points[(i + 1) % n], isLast = i == count - 1
            if !isLast, isSmooth(i) {
                let out = (side(ways[i]) + side(ways[i + 1])) / (1 + Contour.dot(ways[i], ways[i + 1]))
                right.append(p - out)
                left.append(p + out)
                continue
            }
            right.append(p - side(ways[i]))
            left.append(p + side(ways[i]))
            shapes.append(right + left.reversed())
            if !isLast || closed { shapes.append(corner(p, ways[i], ways[(i + 1) % count])) }
            guard !isLast else { break }
            (right, left) = ([p - side(ways[i + 1])], [p + side(ways[i + 1])])
        }
        if !closed {
            shapes.append(end(points[0], ways[0] * -1))
            shapes.append(end(points[n - 1], ways[count - 1]))
        }
        return shapes.filter { $0.count > 2 }
    }

    private func bar(_ a: Spot, _ b: Spot, _ way: Spot) -> [Spot] {
        let side = Spot(-way.y, way.x) * half
        return [a - side, b - side, b + side, a + side]
    }

    private func end(_ p: Spot, _ way: Spot) -> [Spot] {
        switch cap {
        case 1: return Contour.arc(p, half, from: atan2(way.y, way.x) - .pi / 2, by: .pi, scale: scale)
        case 2: return bar(p, p + way * half, way)
        default: return []
        }
    }

    private func corner(_ p: Spot, _ from: Spot, _ to: Spot) -> [Spot] {
        let turn = Contour.cross(from, to), along = Contour.dot(from, to)
        guard abs(turn) > 1e-9 || along < 0 else { return [] }
        let outside = turn > 0 ? -half : half, a = Spot(-from.y, from.x) * outside, b = Spot(-to.y, to.x) * outside
        let shape: [Spot]
        if join == 1 {
            shape = [p] + Contour.arc(p, half, from: atan2(a.y, a.x), by: atan2(turn, along), scale: scale)
        } else if join == 0, 2 <= Self.miterLimit * Self.miterLimit * (1 + along) {
            shape = [p, p + a, p + (a + b) / (1 + along), p + b]
        } else {
            shape = [p, p + a, p + b]
        }
        return turn > 0 ? shape : shape.reversed()
    }
}

extension Affine {
    var isEven: Bool { isStraight && abs(a - d) <= 1e-9 * max(a, d) }
    var stretch: Double { (a * a + b * b + c * c + d * d).squareRoot() }

    func at(_ p: Spot) -> Spot { Spot(a * p.x + c * p.y + tx, b * p.x + d * p.y + ty) }

    func facing(_ rect: CGRect, evenly: Bool) -> Affine {
        let side = isMirrored ? -1.0 : 1, turn = atan2(side * b - c, side * a + d), sine = sin(turn), cosine = cos(turn)
        let across = evenly ? magnitude : abs(a * cosine + b * sine), down = evenly ? magnitude : abs(d * cosine - c * sine)
        let x = Double(rect.midX), y = Double(rect.midY), center = apply(x, y)
        return Affine(a: across, d: down, tx: center.x - across * x, ty: center.y - down * y)
    }
}

extension Shading {
    static func across(_ gradient: Gradient, _ rect: CGRect, on t: Affine) -> Shading? {
        let angle = (gradient.angle - 90) * .pi / 180, way = Spot(cos(angle), sin(angle)), center = Spot(Double(rect.midX), Double(rect.midY))
        let reach = way * ((abs(way.x) * Double(rect.width) + abs(way.y) * Double(rect.height)) / 2)
        return Shading(from: center - reach, to: center + reach, gradient.stops, on: t)
    }
}

extension VectorContent {
    func contours(_ node: VectorNode, stroke: Value = .null, on t: Affine, scale: Double = 1) -> [Contour] {
        let third = 2.0 / 3
        var out: [Contour] = [], points: [Spot] = [], start = t.at(.zero)
        steps(node, stroke: stroke) { verb, p in
            let to = (0..<p.count).map { t.at(Spot(p[$0].x, p[$0].y)) }
            if verb == .move {
                if !points.isEmpty { out.append(Contour(points: points, closed: false)) }
                points = to
                start = to[0]
                return
            }
            let last = points.last ?? start
            if points.isEmpty { points = [start] }
            switch verb {
            case .move: break
            case .line: points.append(to[0])
            case .quad: points += Contour.curve(last, last + (to[0] - last) * third, to[1] + (to[0] - to[1]) * third, to[1], scale: scale)
            case .cubic: points += Contour.curve(last, to[0], to[1], to[2], scale: scale)
            case .close:
                out.append(Contour(points: points, closed: true))
                points = []
            }
        }
        return points.isEmpty ? out : out + [Contour(points: points, closed: false)]
    }
}

extension Canvas {
    var slants: Bool { slant.map { $0.hull != nil || !t.isEven } ?? false }

    private var hull: [Spot]? {
        if let shape = slant?.hull { return shape }
        var shape: [Spot]?
        for clip in clips {
            let own = Contour.rectangle(points(clip.rect).rect, clip.radii.map { $0 / scale }, scale: 1)
            shape = shape.map { Contour.cut(own, by: $0) } ?? own
        }
        return shape
    }

    mutating func follow(_ e: Element, _ turn: Turn?) {
        guard slant == nil, turn != nil || e.style.transform != .null else { return }
        let matrix = turn == nil ? LoomTransform3D(matrix: e.style.transform) : turn?.matrix
        if matrix?.isFlat == true { slant = Slant() }
    }

    func facing(_ e: Element, _ bounds: CGRect) -> Canvas {
        guard slant != nil else { return self }
        switch e.kind {
        case .text where e.style.alongPath != .null: return self
        case .text, .textField, .searchField, .tokenField, .codeField, .timePicker: return facing(bounds, evenly: true)
        default: return self
        }
    }

    func facing(_ rect: CGRect, evenly: Bool = false) -> Canvas {
        guard slant != nil, evenly ? !t.isEven : !t.isStraight else { return self }
        var canvas = self
        canvas.t = t.facing(rect, evenly: evenly)
        return canvas
    }

    func outlined(_ rect: CGRect, _ radii: Radii) -> [Spot] {
        let points = Contour.rectangle(rect, radii, scale: t.stretch).map(t.at)
        return t.isMirrored ? points.reversed() : points
    }

    mutating func narrow(to rect: CGRect, _ radii: Radii) {
        guard slants else { return }
        let shape = outlined(rect, radii)
        slant = Slant(hull: hull.map { Contour.cut(shape, by: $0) } ?? shape, corners: (t, rect, radii))
        if !radii.isZero { clip(to: pixels(Area(t.facing(rect, evenly: false).bounds(rect))), radii) }
    }

    func isShown(by mask: Mask, _ rect: CGRect, _ radii: Radii, _ ink: Ink?, _ gradient: Gradient?) -> Bool {
        guard gradient?.radial == nil else { return false }
        var window = self, shown: Gradient?
        (window.t, window.slant) = (Affine(), nil)
        if let gradient {
            shown = Shading.across(gradient, rect, on: t)?.gradient(over: t.area(rect), alpha: 1)
            if shown == nil { return false }
        }
        return mask.shows(window, t.bounds(rect), radii, ink, shown)
    }

    private func rounded(_ rect: CGRect, _ radii: Radii) -> Radii {
        guard let corners = slant?.corners, let back = corners.pose.inverse else { return radii }
        let same = t.then(back), own = same.bounds(rect), whole = corners.rect
        guard abs(same.b) < 1e-6, abs(same.c) < 1e-6, same.a > 0, same.d > 0,
              max(abs(own.minX - whole.minX), abs(own.minY - whole.minY), abs(own.maxX - whole.maxX), abs(own.maxY - whole.maxY)) < 0.01 else { return radii }
        var out = radii
        (out.tl, out.tr) = (max(out.tl, corners.radii.tl), max(out.tr, corners.radii.tr))
        (out.br, out.bl) = (max(out.br, corners.radii.br), max(out.bl, corners.radii.bl))
        return out
    }

    private func draw(_ shapes: [[Spot]], evenOdd: Bool = false, _ pour: (Area) -> Ink?) {
        var box = Area.nowhere
        loom_path_begin()
        for shape in shapes where shape.count > 2 {
            loom_path_move(Float(shape[0].x), Float(shape[0].y))
            for p in shape.dropFirst() { loom_path_line(Float(p.x), Float(p.y)) }
            loom_path_close()
            for p in shape { box = Area(left: min(box.left, p.x), top: min(box.top, p.y), right: max(box.right, p.x), bottom: max(box.bottom, p.y)) }
        }
        guard !box.isEmpty, let ink = pour(box) else { return }
        loom_path_fill(ink.packed, evenOdd)
    }

    func paint(_ shapes: [[Spot]], _ ink: Ink, across own: Shading? = nil, evenOdd: Bool = false) {
        let shown = hull.map { hull in shapes.map { Contour.cut($0, by: hull) } } ?? shapes
        if let stencil { return draw(shown, evenOdd: evenOdd) { stencil.pour(ink.a * alpha, over: $0.rect) } }
        guard let shading = shading ?? own else {
            if ink.a * alpha > 0 { draw(shown, evenOdd: evenOdd) { _ in ink.faded(alpha) } }
            return
        }
        draw(shown, evenOdd: evenOdd) { box in
            guard let gradient = shading.gradient(over: box, alpha: self.shading == nil ? alpha : ink.a * alpha) else { return nil }
            loom_gradient(Float(gradient.angle))
            for stop in gradient.stops { loom_gradient_stop(Float(stop.at), stop.ink.packed) }
            return ink
        }
    }

    func stroke(_ contours: [Contour], _ nib: Nib, _ ink: Ink, across own: Shading? = nil) {
        paint(contours.flatMap(nib.shapes).map { $0.map(t.at) }, ink, across: own)
    }

    func fillSlanted(_ rect: CGRect, _ radii: Radii, _ ink: Ink?, _ g: Gradient?, border: Double, borderInk: Ink, dash: [Double]) {
        guard rect.width > 0, rect.height > 0, alpha > 0, t.inverse != nil else { return }
        if let stencil, let g {
            var plain = self
            plain.stencil = nil
            return plain.fillSlanted(rect, radii, ink.map(stencil.tint), g.map(stencil.tint), border: border, borderInk: stencil.tint(borderInk), dash: dash)
        }
        if shading == nil, blend != nil || g?.conic != nil {
            var whole = blend == nil ? self : facing(rect)
            whole.slant = nil
            if !whole.t.isStraight { whole.clips = [] }
            whole.fill(rect, blend == nil ? rounded(rect, radii) : radii, ink, gradient: g)
        } else if shading == nil, let g {
            let outline = outlined(rect, radii)
            if let radial = g.radial { rings(outline, g, radial) } else if let across = Shading.across(g, rect, on: t) { paint([outline], ink ?? .clear, across: across) }
        } else if let ink {
            paint([outlined(rect, radii)], ink)
        }
        guard border > 0, borderInk.a > 0 else { return }
        if dash.contains(where: { $0 > 0 }) {
            let middle = rect.insetBy(dx: CGFloat(border / 2), dy: CGFloat(border / 2))
            guard !middle.isNull, middle.width > 0, middle.height > 0 else { return }
            let line = Contour.rectangle(middle, radii.map { max(0, $0 - border / 2) }, scale: t.stretch)
            return stroke([Contour(points: line, closed: true)], Nib(width: border, dash: dash, scale: t.stretch), borderInk)
        }
        let inner = rect.insetBy(dx: CGFloat(border), dy: CGFloat(border)), hole = !inner.isNull && inner.width > 0 && inner.height > 0
        paint([outlined(rect, radii)] + (hole ? [outlined(inner, radii.map { max(0, $0 - border) })] : []), borderInk, evenOdd: true)
    }

    func rimSlanted(_ rect: CGRect, _ radii: Radii, _ g: Gradient, width: Double) {
        let inner = rect.insetBy(dx: CGFloat(width), dy: CGFloat(width)), isHollow = !inner.isNull && inner.width > 0 && inner.height > 0
        guard t.inverse != nil, let across = Shading.across(g, rect, on: t) else { return }
        paint([outlined(rect, radii)] + (isHollow ? [outlined(inner, radii.map { max(0, $0 - width) })] : []), Ink(0, 0, 0), across: across, evenOdd: true)
    }

    private func rings(_ outline: [Spot], _ g: Gradient, _ radial: (center: CGPoint, radius: CGSize)) {
        let w = Double(radial.radius.width), h = Double(radial.radius.height), center = Spot(Double(radial.center.x), Double(radial.center.y))
        guard w > 0, h > 0, let rings = Self.rings(g.stops.map { ($0.at, $0.ink.faded(alpha)) }, max(w, h) * t.magnitude) else { return }
        let edge = hull.map { Contour.cut(outline, by: $0) } ?? outline, count = rings.inks.count - 1
        let circle = Contour.arc(.zero, 1, from: 0, by: 2 * .pi, scale: max(w, h) * t.stretch).dropLast()
        var ellipses = [[Spot]](repeating: [], count: count + 1), isInside = false
        for step in stride(from: count, to: 0, by: -1) {
            let k = Double(step) / Double(count), points = circle.map { t.at(center + $0 * Spot(w * k, h * k)) }
            ellipses[step] = isInside ? points : Contour.cut(points, by: edge)
            isInside = isInside || ellipses[step] == points
        }
        func paint(_ ink: Ink, _ shapes: [[Spot]]) {
            if ink.a > 0 { draw(shapes, evenOdd: true) { _ in ink } }
        }
        switch rings {
        case let .inward(layers):
            paint(layers[0], [edge])
            for step in 1...count { paint(layers[step], [ellipses[count + 1 - step]]) }
        case let .outward(layers):
            for step in 0...count { paint(layers[step], [edge, ellipses[step]]) }
        case let .apart(inks):
            for step in 0..<count { paint(inks[step], [ellipses[step + 1], ellipses[step]]) }
            paint(inks[count], [edge, ellipses[count]])
        }
    }

    func slantedShape(_ c: VectorContent, _ n: VectorNode, _ current: Ink, _ tint: Ink?) {
        var canvas = self
        canvas.shading = nil
        func paint(_ paint: VectorPaint, _ opacity: Float) -> (ink: Ink, across: Shading?)? {
            let k = Double(opacity)
            if stencil != nil, !paint.isNone {
                if case let .color(v) = paint { return (Ink(rgba: v).faded(k), nil) }
                return (Ink(0, 0, 0, k), nil)
            }
            switch paint {
            case .none: return nil
            case let .color(v): return ((tint.map { $0.faded(Double(v & 0xff) / 255) } ?? Ink(rgba: v)).faded(k), nil)
            case .current: return ((tint ?? current).faded(k), nil)
            case let .gradient(index):
                if let tint { return (tint.faded(k), nil) }
                let g = c.gradients[Int(index)]
                guard let first = g.colors.first else { return nil }
                guard !g.radial, g.coords.count >= 4, let box = c.box(n) else { return (Ink(rgba: g.colors[g.colors.count / 2]).faded(k), nil) }
                let unit = g.userSpace ? Affine() : Affine.scale(Double(box.width), Double(box.height)).then(.translation(Double(box.minX), Double(box.minY)))
                let from = Spot(Double(g.coords[0]), Double(g.coords[1])), to = Spot(Double(g.coords[2]), Double(g.coords[3]))
                let stops = zip(g.offsets, g.colors).map { (at: Double($0), ink: Ink(rgba: $1).faded(k)) }
                return (Ink(rgba: first).faded(k), Shading(from: from, to: to, stops, on: c.affine(g.transform).then(unit).then(t)))
            }
        }
        if let fill = paint(n.fill, n.fillOpacity) {
            canvas.paint(c.contours(n, on: t).map(\.points), fill.ink, across: fill.across, evenOdd: n.evenOdd)
        }
        if n.strokeWidth > 0, let stroke = paint(n.stroke, n.strokeOpacity) {
            let dash = n.dashCount > 0 ? (Int(n.dashStart)..<Int(n.dashStart + n.dashCount)).map { Double(c.dashes[$0]) } : []
            canvas.stroke(c.contours(n, on: Affine(), scale: t.stretch), Nib(width: Double(n.strokeWidth), cap: Int(n.cap), join: Int(n.join), dash: dash, scale: t.stretch), stroke.ink, across: stroke.across)
        }
    }
}

extension Painter {
    func slantedPath(_ e: Element, _ c: Canvas, _ content: VectorContent, _ node: VectorNode, on placed: Affine, _ shown: Shown?) {
        let s = e.style, border = shown?.border ?? Double(s.borderWidth), scale = c.t.stretch
        if let ink = shown?.fill.ink ?? palette.ink(s.background ?? s.foreground) {
            c.paint(content.contours(node, on: placed).map(\.points), ink, evenOdd: s.fillRule == "evenOdd")
        }
        guard border > 0, let back = c.t.inverse else { return }
        let caps = ["butt": 0, "round": 1, "square": 2], joins = ["miter": 0, "round": 1, "bevel": 2]
        let dash = s.dash.asList ?? s.dash.fields?["pattern"]?.asList ?? []
        let nib = Nib(width: border, cap: caps[s.lineCap] ?? 0, join: joins[s.lineJoin] ?? 0, dash: dash.compactMap(\.asDouble), scale: scale)
        c.stroke(content.contours(node, stroke: s.stroke, on: placed.then(back), scale: scale), nib, shown?.edge.ink ?? palette.ink(s.borderColor, "separator"))
    }
}
