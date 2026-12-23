import Foundation

public struct LoomReplicateSpec: Equatable {
    public let count: Int
    public let x, y, rotation, scale: CGFloat
    public let delay: Double
    public let fade: Float

    public init?(_ value: Value, limit: Int) {
        guard value != .null else { return nil }
        func number(_ names: String..., default fallback: CGFloat) -> CGFloat {
            guard case let .record(fields) = value else { return fallback }
            for name in names { if let number = fields[name]?.asDouble { return CGFloat(number) } }
            return fallback
        }
        let copies = number("count", "value", default: value.asDouble.map { CGFloat($0) } ?? 1)
        count = copies.isNaN ? 1 : Int(max(1, min(copies, CGFloat(limit))))
        x = number("x", default: 0)
        y = number("y", default: 0)
        rotation = number("rotation", default: 0) * .pi / 180
        scale = number("scale", default: 1)
        delay = Double(number("delay", default: 0))
        fade = Float(number("opacity", "alpha", default: 0))
    }

    public func opacity(_ copy: Int) -> Double { Double(max(0, min(1, 1 + Float(copy) * fade))) }
}
