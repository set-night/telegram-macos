import AppKit
import LoomCore

extension LoomFont {
    var hasItalicDescriptor: Bool { native.fontDescriptor.symbolicTraits.contains(.italic) }
}

extension LoomTheme {
    static var genericRGB: CGColorSpace? { NSColorSpace.genericRGB.cgColorSpace }

    public static func systemColors(dark: Bool) -> [String: CGColor] {
        let named: [String: NSColor] = ["systemBlue": .systemBlue, "systemTeal": .systemTeal, "systemOrange": .systemOrange, "systemYellow": .systemYellow]
        var resolved: [String: CGColor] = [:]
        func resolve() {
            for (name, color) in named { resolved[name] = (color.usingColorSpace(.sRGB) ?? color).cgColor }
        }
        guard #available(macOS 10.14, *), let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) else {
            resolve()
            return resolved
        }
        if #available(macOS 11.0, *) {
            appearance.performAsCurrentDrawingAppearance(resolve)
        } else {
            let saved = NSAppearance.current
            NSAppearance.current = appearance
            resolve()
            NSAppearance.current = saved
        }
        return resolved
    }

    static func brightness(_ c: CGColor, _ amount: CGFloat) -> CGColor? {
        guard let color = NSColor(cgColor: c)?.usingColorSpace(.deviceRGB) else { return nil }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return NSColor(hue: hue, saturation: saturation, brightness: brightness * amount, alpha: alpha).cgColor
    }
}

extension LoomRasterSpace {
    static func of(_ window: NSWindow?) -> CGColorSpace {
        guard let window else { return sRGB }
        return canonical(window.colorSpace?.cgColorSpace ?? (window.screen ?? NSScreen.main)?.colorSpace?.cgColorSpace)
    }

    static func holdsDeepRaster(_ layer: CALayer) -> Bool {
        holdsDeepRaster(layer, children: { $0.sublayers ?? [] }, isDeep: { $0 is ImageLayer && isDeep($0.contents) })
    }
}

final class LoomGroupMask: CALayer {
    override init() {
        super.init()
        backgroundColor = CGColor(gray: 0, alpha: 1)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func action(forKey event: String) -> CAAction? { NSNull() }
}

final class LoomGroupBand: CALayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}
