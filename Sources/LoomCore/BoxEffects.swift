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

public enum LoomBorderEdges {
    public static func rects(_ sides: Value, in size: CGSize) -> [CGRect]? {
        guard case let .record(fields) = sides else { return nil }
        func side(_ name: String) -> CGFloat { max(0, fields[name]?.asDouble.map { CGFloat($0) } ?? 0) }
        let top = side("top"), bottom = side("bottom"), leading = side("leading"), trailing = side("trailing")
        let between = max(0, size.height - top - bottom)
        var rects: [CGRect] = []
        if top > 0 { rects.append(CGRect(x: 0, y: 0, width: size.width, height: top)) }
        if bottom > 0 { rects.append(CGRect(x: 0, y: size.height - bottom, width: size.width, height: bottom)) }
        if leading > 0 { rects.append(CGRect(x: 0, y: top, width: leading, height: between)) }
        if trailing > 0 { rects.append(CGRect(x: size.width - trailing, y: top, width: trailing, height: between)) }
        return rects
    }
}
