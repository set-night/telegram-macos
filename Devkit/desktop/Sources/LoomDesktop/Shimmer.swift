import CLoomHost
import Foundation
import LoomCore

struct ShimmerMask {
    let middle: Double
    let half: Double
    let rest: Double
    let peak: Double

    static func name(_ value: Value) -> String? {
        guard value != .null, let name = value.asString ?? value.fields?["value"]?.asString else { return nil }
        return ["shimmer", "pending", "thinking"].contains(name) ? name : nil
    }

    init?(_ value: Value, width: Double, at time: Double) {
        let fields = value.fields, name = Self.name(value)
        func number(_ key: String) -> Double? { fields?[key]?.asDouble.flatMap { $0.isFinite ? $0 : nil } }
        func progress(_ period: Double, _ curve: String) -> Double {
            LoomTimingCurve(.named(curve)).value(at: time.truncatingRemainder(dividingBy: period) / period)
        }
        switch name {
        case "shimmer":
            let moved: Double = progress(1.6, "easeInOut") * 1.6 - 0.3
            (middle, half, rest, peak) = (moved * width, 0.3 * width, 0.35, 1)
        case "pending", "thinking":
            let thinks = name == "thinking", wide: Double = thinks ? max(80, width) : 80
            let band: Double = number("band").flatMap { $0 > 0 ? max(1, $0) : nil } ?? wide
            let period: Double = number("period") ?? 1, dim: Double = number("alpha") ?? (thinks ? 0.6 : 0.3)
            let moved: Double = progress(max(0.05, min(60, period)), thinks ? "easeInOut" : "easeOut")
            (middle, half, rest, peak) = (moved * (width + band) - band / 2, band / 2, 1, max(0, min(1, dim)))
        default: return nil
        }
    }

    func alpha(at x: Double) -> Double {
        guard half > 0 else { return rest }
        let near: Double = max(0, 1 - abs(x - middle) / half)
        return rest + (peak - rest) * near
    }

    func strips(_ range: ClosedRange<Double>, _ place: (Double) -> Double) -> [(from: Double, to: Double, alpha: Double)] {
        let steps: Double = (abs(peak - rest) / 0.025).rounded(.up)
        let count = max(1, Int(max(0, min(steps, half))))
        var edges: [Double] = [range.lowerBound]
        for step in -count...count {
            let edge: Double = middle + half * Double(step) / Double(count)
            if edge > range.lowerBound, edge < range.upperBound { edges.append(edge) }
        }
        edges.append(range.upperBound)
        return zip(edges, edges.dropFirst()).compactMap { a, b in
            let from = place(a), to = place(b)
            return to > from ? (from, to, alpha(at: (a + b) / 2)) : nil
        }
    }
}

struct ShimmerGradient {
    let gradient: Gradient
    let next: Double

    init?(_ value: Value, _ size: CGSize, _ palette: Palette, at time: Double, snap: (CGPoint) -> CGPoint = { $0 }) {
        guard case let .record(g) = value, g["type"]?.asString == "shimmer", case let .list(items)? = g["colors"], items.count >= 2, size.width > 0, size.height > 0 else { return nil }
        func number(_ key: String) -> Double? { g[key]?.asDouble.flatMap { $0.isFinite ? $0 : nil } }
        func pair(_ key: String) -> (x: Double, y: Double)? {
            guard let xy = g[key]?.asList, xy.count == 2, let x = xy[0].asDouble, let y = xy[1].asDouble else { return nil }
            return (x, y)
        }
        let inks = items.prefix(3).map { palette.ink(ColorRef($0), "clear") }
        let vertical = g["vertical"]?.isTruthy ?? false, waits = g["static"]?.isTruthy ?? false
        let wide: Double = vertical ? 250 : 320, long: Double = waits ? 0.7 : 1.5
        let band = max(1, number("band") ?? wide), duration = max(0.05, number("duration") ?? long), period = waits ? max(2, duration) : duration
        let phase = time.truncatingRemainder(dividingBy: period), rests = phase >= duration
        next = rests ? period - phase : 1.0 / 60
        let length = Double(vertical ? size.height : size.width), origin = pair("at").map { vertical ? $0.y : $0.x } ?? 0
        let area = pair("within").flatMap { $0.x > 0 && $0.y > 0 ? min(16_384, vertical ? $0.y : $0.x) : nil } ?? length
        let moved: Double = rests ? 0 : LoomTimingCurve(.named("easeOut")).value(at: phase / duration)
        let start: Double = moved * (area + band) - band - origin
        func shown(_ ink: Ink) -> Ink { ink.a > 0 ? ink : inks[1].opaque(0) }
        let base = shown(inks[0]), under = shown((inks.count > 2 ? inks[2] : inks[0]).over(base)), lit = shown(inks[1].over(under))
        func place(_ edge: Double) -> Double {
            let at = snap(vertical ? CGPoint(x: 0, y: edge) : CGPoint(x: edge, y: 0))
            return Double(vertical ? at.y : at.x) / length
        }
        let from = place(start), to = place(start + band), middle = place(start + band / 2)
        var stops: [(at: Double, ink: Ink)] = []
        if to > 0, from < 1 {
            func ink(_ at: Double) -> Ink {
                let away: Double = abs(at - middle) / max(1e-6, at < middle ? middle - from : to - middle)
                return under.mixed(lit, max(0, 1 - away))
            }
            if from > 0 { stops += [(0, base), (from, base)] }
            stops.append((max(0, from), ink(max(0, from))))
            if middle > 0, middle < 1 { stops.append((middle, lit)) }
            stops.append((min(1, to), ink(min(1, to))))
            if to < 1 { stops += [(to, base), (1, base)] }
        } else {
            stops = [(0, base), (1, base)]
        }
        gradient = Gradient(stops: stops, angle: vertical ? 180 : 90)
    }
}

extension Ink {
    func over(_ below: Ink) -> Ink {
        let rest = below.a * (1 - a), sum = a + rest
        guard sum > 0 else { return .clear }
        return Ink((r * a + below.r * rest) / sum, (g * a + below.g * rest) / sum, (b * a + below.b * rest) / sum, sum)
    }
}

extension Affine {
    func snapped(_ p: CGPoint, scale: Double) -> CGPoint {
        guard isStraight else { return p }
        let x: Double = ((a * Double(p.x) + tx) * scale).rounded() / scale, y: Double = ((d * Double(p.y) + ty) * scale).rounded() / scale
        return CGPoint(x: (x - tx) / a, y: (y - ty) / d)
    }
}

extension Painter {
    func shimmer(_ value: Value, _ c: Canvas, _ bounds: CGRect) -> Gradient? {
        guard let shimmer = ShimmerGradient(value, bounds.size, palette, at: time, snap: { c.t.snapped($0, scale: GlassHost.scale) }) else { return nil }
        if c.t.area(bounds).touches(Area(window)) { again(shimmer.next) }
        return shimmer.gradient
    }

    func shimmers(_ e: Element, _ look: Look, _ canvas: Canvas, _ visible: Area) -> Bool {
        guard shimmering !== e, ShimmerMask.name(e.style.mask) != nil else { return false }
        let shown = animated(e), frame = shown?.frame ?? e.frame, t = (shown?.turn.pose(frame) ?? pose(e)).then(canvas.t)
        guard frame.width > 0, t.isStraight, t.area(CGRect(origin: .zero, size: frame.size)).touches(visible),
              let mask = ShimmerMask(e.style.mask, width: Double(frame.width), at: time) else { return false }
        again(1.0 / 60)
        let outer = shimmering, scale = GlassHost.scale
        shimmering = e
        defer { shimmering = outer }
        let left = (Double(window.minX) - t.tx) / t.a, right = (Double(window.maxX) - t.tx) / t.a
        for strip in mask.strips(left...right, { ((t.a * $0 + t.tx) * scale).rounded() / scale }) {
            let area = Area(left: strip.from, top: Double(window.minY), right: strip.to, bottom: Double(window.maxY))
            guard area.touches(visible) else { continue }
            var c = canvas
            c.alpha *= strip.alpha
            loom_clip_push(Float(area.left), Float(area.top), Float(area.width), Float(area.height))
            draw(e, look, c, visible.shared(area))
            loom_clip_pop()
        }
        return true
    }
}
