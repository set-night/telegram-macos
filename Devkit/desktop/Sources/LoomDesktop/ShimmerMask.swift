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

extension Painter {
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
