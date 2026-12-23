import Foundation
import LoomCore

struct ColorPickerRedraw: OptionSet {
    let rawValue: Int
    static let plane = ColorPickerRedraw(rawValue: 1)
    static let bar = ColorPickerRedraw(rawValue: 2)
    static let knob = ColorPickerRedraw(rawValue: 4)
    static let all: ColorPickerRedraw = [.plane, .bar, .knob]

    static func needed(from old: LoomHSV, to new: LoomHSV) -> ColorPickerRedraw {
        guard new != old else { return [] }
        var parts: ColorPickerRedraw = .knob
        if new.brightness != old.brightness { parts.insert(.plane) }
        if new.hue != old.hue || new.saturation != old.saturation { parts.insert(.bar) }
        return parts
    }
}

struct ColorPickerKnobPlacement: Equatable {
    let frame: CGRect
    let phase: CGPoint

    init(_ knob: CGRect, scale: CGFloat) {
        let origin = CGPoint(x: (knob.minX * scale).rounded(.down) / scale, y: (knob.minY * scale).rounded(.down) / scale)
        frame = CGRect(x: origin.x, y: origin.y, width: knob.width + 1, height: knob.height + 1)
        phase = CGPoint(x: knob.minX - origin.x, y: knob.minY - origin.y)
    }
}

enum LoomRasterExtent {
    static let maximumSide: CGFloat = 8192

    static func pixels(_ size: CGSize, scale: CGFloat) -> (width: Int, height: Int)? {
        let width = (size.width * scale).rounded(.up), height = (size.height * scale).rounded(.up)
        guard width > 0, height > 0, width <= maximumSide, height <= maximumSide else { return nil }
        return (Int(width), Int(height))
    }
}
