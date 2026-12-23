import Foundation
import PlatformMac
import PlatformServices

private func imageByteCost(_ image: CGImage) -> Int { image.bytesPerRow * image.height }

extension UniqueGiftPixels {
    public func image(colorSpace: CGColorSpace = UniqueGiftBackgroundRenderer.colorSpace) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: info,
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

public final class UniqueGiftGlyph {
    public let mask: UniqueGiftMask
    private let blank: CGImage
    private let lock = NSLock()
    private var builtTemplate: CGImage?

    public init?(image: CGImage) {
        guard let pixels = PlatformImage(image).pixels(width: image.width, height: image.height, colorSpace: .sRGB),
              let mask = UniqueGiftMask(width: image.width, height: image.height, alphaOf: [UInt8](pixels.premultipliedRGBA)),
              let blank = UniqueGiftPixels(width: 1, height: 1).image() else { return nil }
        (self.mask, self.blank) = (mask, blank)
    }

    public var template: CGImage {
        lock.lock()
        defer { lock.unlock() }
        if let builtTemplate { return builtTemplate }
        let template = mask.template.image() ?? blank
        builtTemplate = template
        return template
    }

    var hasTemplate: Bool {
        lock.lock()
        defer { lock.unlock() }
        return builtTemplate != nil
    }

    var byteCost: Int {
        lock.lock()
        defer { lock.unlock() }
        return mask.values.count + (builtTemplate.map(imageByteCost) ?? 0)
    }
}

public enum UniqueGiftBackgroundRenderer {
    public static let colorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    public static let glyphPixelSize: Int = 96

    public static func renderColorSpace(_ target: CGColorSpace?) -> CGColorSpace {
        guard let target = target, target.model == .rgb, target.supportsOutput else {
            return colorSpace
        }
        return target
    }

    public static func makeImage(geometry: UniqueGiftBackgroundGeometry, colors: UniqueGiftColors, glyph: UniqueGiftMask?, scale: CGFloat, colorSpace targetColorSpace: CGColorSpace? = nil, placeholder: Bool = false) -> CGImage? {
        let space = renderColorSpace(targetColorSpace), convert = converter(to: space)
        return UniqueGiftBackgroundRaster.draw(geometry: geometry, colors: colors, glyph: glyph, scale: scale, placeholder: placeholder, convert: convert)?.image(colorSpace: space)
    }

    private static func converter(to space: CGColorSpace) -> (UniqueGiftBackgroundRaster.Color) -> UniqueGiftBackgroundRaster.Color {
        guard !CFEqual(space, colorSpace) else { return { $0 } }
        return { color in
            let source = CGColor(colorSpace: colorSpace, components: [CGFloat(color.x), CGFloat(color.y), CGFloat(color.z), 1])
            guard let components = source?.converted(to: space, intent: .defaultIntent, options: nil)?.components, components.count == 4 else { return color }
            return UniqueGiftBackgroundRaster.Color(Float(components[0]), Float(components[1]), Float(components[2]))
        }
    }
}

public typealias UniqueGiftGlyphCache = UniqueGiftGlyphStore<UniqueGiftGlyph>
public typealias UniqueGiftBackgroundKey = UniqueGiftBackgroundRequest<CGColorSpace>
public typealias UniqueGiftBackgroundCache = UniqueGiftImageCache<UniqueGiftBackgroundKey, CGImage>

extension UniqueGiftBackgroundRequest where Space == CGColorSpace {
    public init(geometry: UniqueGiftBackgroundGeometry, colors: UniqueGiftColors, glyphId: Int64?, scale: CGFloat, colorSpace: CGColorSpace = UniqueGiftBackgroundRenderer.colorSpace) {
        self.init(geometry: geometry, colors: colors, glyphId: glyphId, scale: scale, renderSpace: UniqueGiftBackgroundRenderer.renderColorSpace(colorSpace))
    }

    fileprivate func render(glyph: UniqueGiftMask?) -> CGImage? {
        UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: glyph, scale: scale, colorSpace: colorSpace)
    }
}

extension UniqueGiftImageCache where Key == UniqueGiftBackgroundKey, Image == CGImage {
    public static let shared = UniqueGiftBackgroundCache(byteLimit: 16 * 1024 * 1024, idleTimeout: 5.0 * 60.0, unusedIdleTimeout: 60.0, sweepInterval: 30.0)

    public convenience init(byteLimit: Int, idleTimeout: TimeInterval = .infinity, unusedIdleTimeout: TimeInterval = .infinity, sweepInterval: TimeInterval = 60.0) {
        let queue = DispatchQueue(label: "org.telegram.uniqueGiftBackgroundCache.sweep", qos: .utility)
        self.init(costLimit: byteLimit, idleTimeout: idleTimeout, unusedIdleTimeout: unusedIdleTimeout, sweepInterval: sweepInterval, queue: queue, clock: { Date.timeIntervalSinceReferenceDate }) { entries, key in
            Self.retainCount(entries, key) <= Self.soleOwnerRetainCount
        }
    }

    var byteCount: Int { totalCost }

    public func image(for key: UniqueGiftBackgroundKey, glyph: UniqueGiftMask?) -> CGImage? {
        background(for: key, byteCost: imageByteCost) { key.render(glyph: glyph) }
    }

    public func store(_ image: CGImage, for key: UniqueGiftBackgroundKey) {
        storeBackground(image, for: key, cost: imageByteCost(image))
    }

    @inline(never)
    private static func retainCount(_ entries: [UniqueGiftBackgroundKey: Entry], _ key: UniqueGiftBackgroundKey) -> Int {
        guard let image = entries[key]?.image else { return Int.max }
        return CFGetRetainCount(image)
    }

    private static let probeKey = UniqueGiftBackgroundKey(geometry: .item(size: CGSize(width: 1.0, height: 1.0), giftCenterY: 0.0, cornerRadius: 0.0, patternOnly: true), colors: UniqueGiftColors(centerRGB: 0, edgeRGB: 0, patternRGB: 0), glyphId: nil, scale: 1.0)

    static let soleOwnerRetainCount: Int = {
        let entries = probeEntries()
        return entries.isEmpty ? 0 : retainCount(entries, probeKey)
    }()

    @inline(never)
    private static func probeEntries() -> [UniqueGiftBackgroundKey: Entry] {
        guard let image = probeKey.render(glyph: nil) else { return [:] }
        return [probeKey: Entry(image: image, cost: 0, lastUse: 0, lastUseTime: 0)]
    }
}
