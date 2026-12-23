import Foundation

public struct LoomCornerRadii: Hashable {
    public var topLeading: CGFloat = 0, topTrailing: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0
    public var continuous = false
    public var drawn = false
    public var masked = false
    public var clampsToBounds = true

    public init() {}

    public init?(_ v: Value, fallback: CGFloat) {
        guard case let .record(r) = v else { return nil }
        continuous = r["curve"]?.text == "continuous"
        drawn = r["curve"]?.text == "drawn"
        masked = r["curve"]?.text == "path"
        clampsToBounds = r["clamp"] != .bool(false)
        func radius(_ name: String) -> CGFloat? { r[name]?.asDouble.map { CGFloat($0) } }
        let all = radius("all") ?? fallback
        topLeading = max(0, radius("topLeading") ?? all)
        topTrailing = max(0, radius("topTrailing") ?? all)
        bottomLeading = max(0, radius("bottomLeading") ?? all)
        bottomTrailing = max(0, radius("bottomTrailing") ?? all)
    }

    public var uniform: CGFloat? {
        var value: CGFloat = 0
        for r in [topLeading, topTrailing, bottomLeading, bottomTrailing] where r > 0 {
            if value > 0 && r != value { return nil }
            value = r
        }
        return value
    }

    public func fitted(in size: CGSize, inset: CGFloat = 0) -> LoomCornerRadii {
        let limit = min(size.width, size.height) / 2
        var out = self
        func each(_ change: (CGFloat) -> CGFloat) {
            (out.topLeading, out.topTrailing) = (change(out.topLeading), change(out.topTrailing))
            (out.bottomLeading, out.bottomTrailing) = (change(out.bottomLeading), change(out.bottomTrailing))
        }
        guard masked else {
            each { max(0, min($0 - inset, limit)) }
            return out
        }
        each { max(0, $0 - inset) }
        func fit(_ side: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { a + b > side ? max(0, side) / (a + b) : 1 }
        let scale = min(fit(size.width, out.topLeading, out.topTrailing), fit(size.width, out.bottomLeading, out.bottomTrailing),
                        fit(size.height, out.topLeading, out.bottomLeading), fit(size.height, out.topTrailing, out.bottomTrailing))
        each { $0 * scale }
        return out
    }

    public struct Side: Equatable {
        public let end: CGPoint
        public let corner: CGPoint
        public let next: CGPoint
        public let radius: CGFloat
    }

    public func outline(_ rect: CGRect, inset: CGFloat = 0) -> (start: CGPoint, sides: [Side]) {
        let r = rect.insetBy(dx: inset, dy: inset), c = fitted(in: r.size, inset: inset)
        return (CGPoint(x: r.minX + c.topLeading, y: r.minY), [
            Side(end: CGPoint(x: r.maxX - c.topTrailing, y: r.minY), corner: CGPoint(x: r.maxX, y: r.minY), next: CGPoint(x: r.maxX, y: r.minY + c.topTrailing), radius: c.topTrailing),
            Side(end: CGPoint(x: r.maxX, y: r.maxY - c.bottomTrailing), corner: CGPoint(x: r.maxX, y: r.maxY), next: CGPoint(x: r.maxX - c.bottomTrailing, y: r.maxY), radius: c.bottomTrailing),
            Side(end: CGPoint(x: r.minX + c.bottomLeading, y: r.maxY), corner: CGPoint(x: r.minX, y: r.maxY), next: CGPoint(x: r.minX, y: r.maxY - c.bottomLeading), radius: c.bottomLeading),
            Side(end: CGPoint(x: r.minX, y: r.minY + c.topLeading), corner: CGPoint(x: r.minX, y: r.minY), next: CGPoint(x: r.minX + c.topLeading, y: r.minY), radius: c.topLeading),
        ])
    }
}
