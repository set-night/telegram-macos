import LoomGeometry

public struct LoomHSV: Equatable {
    public var hue: CGFloat
    public var saturation: CGFloat
    public var brightness: CGFloat

    public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    public init?(hex: String) {
        guard let packed = LoomHSV.packed(hex) else { return nil }
        self.init(packed: packed)
    }

    init(packed: UInt32) {
        let color = LoomHSBColor(red: Double((packed >> 16) & 0xff) / 255, green: Double((packed >> 8) & 0xff) / 255, blue: Double(packed & 0xff) / 255)
        self.init(hue: CGFloat(color.hue), saturation: CGFloat(color.saturation), brightness: CGFloat(color.brightness))
    }

    public var rgb: (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let color = LoomHSBColor(hue: Double(hue), saturation: Double(saturation), brightness: Double(brightness)).rgb
        return (CGFloat(color.red), CGFloat(color.green), CGFloat(color.blue))
    }

    public var hex: String {
        let digits = String(packed, radix: 16)
        return "#" + String(repeating: "0", count: 6 - digits.count) + digits
    }

    var packed: UInt32 {
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(1, max(0, v)) * 255).rounded()) }
        let color = rgb
        return byte(color.red) << 16 | byte(color.green) << 8 | byte(color.blue)
    }

    static func packed(_ hex: String) -> UInt32? {
        let digits = (hex.hasPrefix("#") ? hex.dropFirst() : hex[...]).prefix(6)
        guard digits.utf8.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(digits, radix: 16)
    }
}

public struct ColorPickerGeometry: Equatable {
    public enum Part: Equatable { case color, brightness }

    public static let knobSide: CGFloat = 45
    public static let pointerSize = CGSize(width: 12, height: 42)
    private static let inset: CGFloat = 42

    public let size: CGSize
    private let picksWithoutPlane: Bool

    public init(size: CGSize, picksWithoutPlane: Bool = false) {
        self.size = size
        self.picksWithoutPlane = picksWithoutPlane
    }

    public var planeFrame: CGRect { CGRect(x: 0, y: 0, width: size.width, height: max(0, size.height - 40)) }
    public var barFrame: CGRect { CGRect(x: Self.inset, y: size.height - 40, width: max(0, size.width - Self.inset * 2), height: 29) }

    public func knobFrame(_ hsv: LoomHSV) -> CGRect {
        let side = Self.knobSide, plane = planeFrame.size
        let x = -side / 2 + plane.width * hsv.hue
        let y = -side / 2 + plane.height * (1 - hsv.saturation)
        return CGRect(x: max(0, min(x, plane.width - side)), y: max(0, min(y, plane.height - side)), width: side, height: side)
    }

    public func pointerFrame(_ brightness: CGFloat) -> CGRect {
        let x = Self.inset - Self.pointerSize.width / 2 + barFrame.width * (1 - brightness)
        return CGRect(origin: CGPoint(x: x, y: size.height - 46), size: Self.pointerSize)
    }

    public static var pointerMarks: [[CGPoint]] {
        let edge: CGFloat = 0.5, height: CGFloat = 6, size = pointerSize
        let right = size.width - edge, middle = size.width / 2, bottom = size.height - edge
        return [
            [CGPoint(x: edge, y: edge), CGPoint(x: right, y: edge), CGPoint(x: middle, y: edge + height)],
            [CGPoint(x: edge, y: bottom), CGPoint(x: middle, y: bottom - height), CGPoint(x: right, y: bottom)],
        ]
    }

    public func part(at location: CGPoint, brightness: CGFloat) -> Part {
        guard barFrame.width > 0 else { return .color }
        return barFrame.contains(location) || pointerFrame(brightness).contains(location) ? .brightness : .color
    }

    public func pick(_ part: Part, at location: CGPoint, dragging: Bool, from hsv: LoomHSV) -> LoomHSV {
        func unit(_ v: CGFloat) -> CGFloat { v > 0 ? min(1, v) : 0 }
        let bar = barFrame
        var next = hsv
        switch part {
        case .color:
            guard size.width > 0, picksWithoutPlane || size.height > 40 else { return hsv }
            next.hue = unit((dragging ? max(1, location.x) : location.x) / size.width)
            next.saturation = unit(1 - location.y / (size.height - 40))
        case .brightness:
            guard bar.width > 0 else { return hsv }
            next.brightness = unit(1 - (location.x - bar.minX) / bar.width)
        }
        return next
    }
}

public struct ColorPickerState: Equatable {
    public private(set) var hsv = LoomHSV(hue: 0, saturation: 1, brightness: 1)
    private var applied: UInt32?
    private var part: ColorPickerGeometry.Part?
    private var reported: UInt32?
    private let picksWithoutPlane: Bool

    public init(picksWithoutPlane: Bool = false) { self.picksWithoutPlane = picksWithoutPlane }

    public mutating func apply(_ hex: String?) {
        guard let color = hex.flatMap(LoomHSV.packed), color != applied else { return }
        applied = color
        if color != hsv.packed { hsv = LoomHSV(packed: color) }
    }

    public mutating func press(at location: CGPoint, in size: CGSize) -> String {
        let geometry = ColorPickerGeometry(size: size, picksWithoutPlane: picksWithoutPlane), part = geometry.part(at: location, brightness: hsv.brightness)
        self.part = part
        hsv = geometry.pick(part, at: location, dragging: false, from: hsv)
        return report()
    }

    public mutating func drag(to location: CGPoint, in size: CGSize) -> String? {
        guard let part else { return nil }
        hsv = ColorPickerGeometry(size: size, picksWithoutPlane: picksWithoutPlane).pick(part, at: location, dragging: true, from: hsv)
        return hsv.packed == reported ? nil : report()
    }

    public mutating func release() -> String? {
        guard part != nil else { return nil }
        part = nil
        return report()
    }

    public mutating func cancel() { part = nil }

    private mutating func report() -> String {
        reported = hsv.packed
        return hsv.hex
    }
}
