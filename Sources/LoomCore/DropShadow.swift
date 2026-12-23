import Foundation
import LoomGeometry

public struct LoomDropShadow: Equatable {
    public let color: ColorRef?
    public let radius: Double
    public let opacity: Double
    public let x: Double
    public let y: Double
    public let followsContent: Bool

    public init?(_ style: Value) {
        guard case let .record(fields) = style else { return nil }
        func number(_ key: String) -> Double? { fields[key]?.asDouble }
        let radius = number("radius") ?? 6
        self.radius = radius
        color = fields["color"].flatMap { ColorRef($0) }
        opacity = number("opacity") ?? 0.18
        x = number("x") ?? 0
        y = number("y") ?? radius / 3
        followsContent = fields["path"] == .bool(false)
    }
}
