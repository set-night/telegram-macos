import AppKit
import LoomCore
#if canImport(WebKit)
import WebKit
#endif

public extension NSColor {
    static var loomSeparator: NSColor {
        if #available(macOS 10.14, *) { return separatorColor }
        return gridColor
    }

    static var loomIndigo: NSColor {
        if #available(macOS 10.15, *) { return systemIndigo }
        return NSColor(srgbRed: 88 / 255, green: 86 / 255, blue: 214 / 255, alpha: 1)
    }

    static var loomAccent: NSColor {
        if #available(macOS 10.14, *) { return controlAccentColor }
        return selectedControlColor
    }
}

extension NSColor {
    public var loomSRGBHex: String {
        loomSRGBHex(uppercase: true)
    }

    public func loomHex(in colorSpace: NSColorSpace, uppercase: Bool = true) -> String? {
        guard colorSpace.colorSpaceModel == .rgb, let converted = usingColorSpace(colorSpace) else { return nil }
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        converted.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return loomFormatRGBAHex(red: red, green: green, blue: blue, alpha: alpha, uppercase: uppercase)
    }

    public func loomSRGBHex(uppercase: Bool = true, fallback: String = "#00000000") -> String {
        loomHex(in: .sRGB, uppercase: uppercase) ?? fallback
    }

    public func loomDeviceRGBHex(uppercase: Bool = true, fallback: String = "#00000000") -> String {
        loomHex(in: .deviceRGB, uppercase: uppercase) ?? fallback
    }
}

public extension MTLDevice {
    var loomUnifiedMemory: Bool {
        if #available(macOS 10.15, *) { return hasUnifiedMemory }
        return false
    }
}

public extension ProcessInfo {
    var loomLowPowerMode: Bool {
        if #available(macOS 12.0, *) { return isLowPowerModeEnabled }
        return false
    }
}

public extension NSScreen {
    var loomMaximumFramesPerSecond: Int {
        LoomFrameClock.benchRate ?? frameRate
    }
}

public var uiLocalizationFunc: ((String) -> String)?

public func localizedString(_ key: String) -> String {
    uiLocalizationFunc?(key) ?? NSLocalizedString(key, comment: "")
}

public func delay(_ delay: Double, onQueue queue: DispatchQueue = .main, closure: @escaping () -> Void) {
    queue.asyncAfter(deadline: .now() + delay, execute: closure)
}

#if canImport(WebKit)
public final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private let f: (WKScriptMessage) -> Void

    public init(_ f: @escaping (WKScriptMessage) -> Void) {
        self.f = f
        super.init()
    }

    public func userContentController(_ controller: WKUserContentController, didReceive scriptMessage: WKScriptMessage) {
        f(scriptMessage)
    }
}
#endif

public extension NSTextField {
    func setCursorToEnd() {
        let end = NSRange(location: stringValue.utf16.count, length: 0)
        textView?.setSelectedRange(end)
    }

    var textView: NSTextView? {
        let textView = window?.fieldEditor(true, for: self) as? NSTextView
        textView?.backgroundColor = .clear
        textView?.drawsBackground = true
        return textView
    }
}

public class WindowSaver: NSObject, NSCoding {
    public var rect: NSRect
    public let requiredName: String
    public var isFullScreen: Bool
    private static let archivedClassName = "TGUIKit.WindowSaver"
    private var pendingSave: DispatchWorkItem?

    public init(name: String, rect: NSRect, isFullScreen: Bool) {
        self.rect = rect
        requiredName = name
        self.isFullScreen = isFullScreen
    }

    required public init?(coder aDecoder: NSCoder) {
        guard let name = aDecoder.decodeObject(forKey: "name") as? String else { return nil }
        rect = aDecoder.decodeRect(forKey: "rect")
        requiredName = name
        isFullScreen = aDecoder.decodeBool(forKey: "isFullScreen")
    }

    public func encode(with aCoder: NSCoder) {
        aCoder.encode(rect, forKey: "rect")
        aCoder.encode(requiredName, forKey: "name")
        aCoder.encode(isFullScreen, forKey: "isFullScreen")
    }

    public static func find(name: String, frame: NSRect, isFullScreen: Bool) -> WindowSaver {
        let key = "window_saver_".appending(name)
        if let data = UserDefaults.standard.data(forKey: key), let saved = decode(data) {
            return saved
        }
        return WindowSaver(name: name, rect: frame, isFullScreen: isFullScreen)
    }

    public static func decode(_ data: Data) -> WindowSaver? {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        unarchiver.requiresSecureCoding = false
        unarchiver.decodingFailurePolicy = .setErrorAndReturn
        unarchiver.setClass(WindowSaver.self, forClassName: archivedClassName)
        unarchiver.setClass(WindowSaver.self, forClassName: "_TtC7TGUIKit11WindowSaver")
        defer { unarchiver.finishDecoding() }
        return unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? WindowSaver
    }

    public func archivedData() -> Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.setClassName(Self.archivedClassName, for: WindowSaver.self)
        archiver.encode(self, forKey: NSKeyedArchiveRootObjectKey)
        return archiver.encodedData
    }

    public func save() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let user = UserDefaults.standard
            user.set(self.archivedData(), forKey: "window_saver_".appending(self.requiredName))
            user.synchronize()
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    deinit {
        pendingSave?.cancel()
    }
}

extension MTLCommandBuffer {
    var loomGPUSeconds: Double {
        guard #available(macOS 10.15, *) else { return 0 }
        return gpuEndTime - gpuStartTime
    }
}


private struct IconTintKey: Hashable {
    let source: ObjectIdentifier
    let color: CGColor
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let flipX: Bool
    let flipY: Bool
}

private let iconTintsLock = NSLock()
private let iconTintsCache = LoomImageCache<IconTintKey>(byteLimit: 1024 * 1024, countLimit: 64)

public extension WindowColorSpace {
    static func apply(to window: NSWindow) {
        if usesSRGB { window.colorSpace = .sRGB }
    }
}

public typealias UIImage = NSImage

public extension LoomImageTransform {
    static func undoOrientation(_ orientation: CGImagePropertyOrientation, of image: CGImage) -> CGImage? {
        undoOrientation(rawValue: orientation.rawValue, of: image)
    }
}

public extension NSImage {
    var _cgImage: CGImage? {
        cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    convenience init(cgImage: CGImage, scale: CGFloat, orientation: CGImagePropertyOrientation) {
        self.init(cgImage: cgImage, size: cgImage.systemSize)
    }
}

extension NSImage {
    func precomposed(_ color: CGColor? = nil, flipVertical: Bool = false, flipHorizontal: Bool = false, scale: CGFloat = System.backingScale, zoom: CGFloat = 1) -> CGImage {
        var rect = CGRect(x: 0, y: 0, width: size.width * zoom, height: size.height * zoom)
        let scale = scale.isZero ? System.backingScale : scale
        guard let image = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return CGContext.bitmap(size: rect.size, scale: scale, clear: true).makeImage()!
        }
        let key = color.flatMap { color -> IconTintKey? in
            guard zoom == 1, size.width <= 64, size.height <= 64 else { return nil }
            return IconTintKey(source: ObjectIdentifier(image), color: color, width: size.width, height: size.height, scale: scale, flipX: flipHorizontal, flipY: flipVertical)
        }
        if let key {
            iconTintsLock.lock()
            let cached = iconTintsCache.get(key, owner: image) ?? nil
            iconTintsLock.unlock()
            if let cached { return cached }
        }
        let result: CGImage
        if let color, !flipVertical, !flipHorizontal, zoom == 1, CGFloat(image.width) == size.width * scale, CGFloat(image.height) == size.height * scale {
            result = LoomImageTransform.tinted(image, color: color, space: deviceColorSpace)
        } else {
            let context = CGContext.bitmap(size: rect.size, scale: scale, clear: true)
            context.withFlippedContext(horizontal: flipHorizontal, vertical: flipVertical) { ctx in
                ctx.interpolationQuality = .high
                guard let color else { ctx.draw(image, in: rect); return }
                let mask = CGRect(origin: .zero, size: ctx.size)
                ctx.clip(to: mask, mask: image)
                ctx.setFillColor(color)
                ctx.fill(mask)
            }
            result = context.makeImage()!
        }
        if let key, result.bytesPerRow * result.height <= 64 * 1024 {
            iconTintsLock.lock()
            iconTintsCache.set(key, result, owner: image)
            iconTintsLock.unlock()
        }
        return result
    }
}

extension LoomSymbolStyle {
    private struct SizeKey: Hashable {
        let name: String
        let size: CGFloat
        let weight: String
    }

    private static let lock = NSLock()
    private static var naturalSizes: [SizeKey: CGSize] = [:]

    static func naturalSize(_ e: Element) -> CGSize? {
        guard #available(macOS 11.0, *), let style = of(e, name: e.style.image), style.size > 0, isAvailable(e.style.image) else { return nil }
        let key = SizeKey(name: e.style.image, size: style.size, weight: style.weight ?? e.effectiveFont.weight ?? "regular")
        lock.lock()
        let known = naturalSizes[key]
        lock.unlock()
        if let known { return known }
        let config = NSImage.SymbolConfiguration(pointSize: key.size, weight: LoomTheme.weight(key.weight).native)
        guard let size = NSImage(systemSymbolName: key.name, accessibilityDescription: nil)?.withSymbolConfiguration(config)?.size, size.width > 0, size.height > 0 else { return nil }
        lock.lock()
        if naturalSizes.count >= 256 { naturalSizes.removeAll() }
        naturalSizes[key] = size
        lock.unlock()
        return size
    }

}

extension LoomHapticKind {
    var feedbackPattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .generic: return .generic
        case .alignment: return .alignment
        case .levelChange: return .levelChange
        }
    }
}

extension LoomHapticTiming {
    var performanceTime: NSHapticFeedbackManager.PerformanceTime {
        switch self {
        case .now: return .now
        case .drawCompleted: return .drawCompleted
        }
    }
}

public final class LoomSystemHapticPerformer: LoomHapticPerformer {
    public init() {}

    public func perform(_ kind: LoomHapticKind, timing: LoomHapticTiming) {
        NSHapticFeedbackManager.defaultPerformer.perform(kind.feedbackPattern, performanceTime: timing.performanceTime)
    }
}

enum LoomApplicationActivity {
    static var isActive: Bool { NSApplication.shared.isActive }
}

enum LoomWindowActivity {
    static let shared = LoomWindowActivityObserver<NSWindow, LoomView>(
        windowOfView: { $0.window },
        changes: [
            NSWindow.didBecomeKeyNotification: .key,
            NSWindow.didResignKeyNotification: .key,
            NSWindow.didBecomeMainNotification: .main,
            NSWindow.didResignMainNotification: .main,
            NSApplication.didBecomeActiveNotification: .application,
            NSApplication.didResignActiveNotification: .application,
            NSWindow.didChangeOcclusionStateNotification: .occlusion
        ]
    ) { view, change in
        switch change {
        case .key:
            view.windowKeyChanged()
        case .main, .application:
            view.syncWindowMaterials()
        case .occlusion:
            view.renderer.dustFrozen = view.freezesWindowParticles
            guard LoomView.nativeEmojiPlayback || view.renderer.playsInBackgroundWindow else {
                view.renderer.updateHostedVisibility()
                return
            }
            view.refreshInlinePlayback()
        }
    }
}

extension LoomFont {
    var hasItalicDescriptor: Bool { native.fontDescriptor.symbolicTraits.contains(.italic) }
}

extension LoomTheme {
    static var genericRGB: CGColorSpace? { NSColorSpace.genericRGB.cgColorSpace }

    public static func systemColors(dark: Bool) -> [String: CGColor] {
        let named: [String: NSColor] = LoomThemeBackendPolicy.systemColors(
            blue: .systemBlue, teal: .systemTeal, orange: .systemOrange, yellow: .systemYellow
        )
        var resolved: [String: CGColor] = [:]
        func resolve() {
            for (name, color) in named { resolved[name] = (color.usingColorSpace(.sRGB) ?? color).cgColor }
        }
        guard #available(macOS 10.14, *),
              let appearance = NSAppearance(named: LoomThemeBackendPolicy.appearance(dark: dark, lightName: .aqua, darkName: .darkAqua)) else {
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
        return NSColor(hue: hue, saturation: saturation,
                       brightness: LoomThemeBackendPolicy.brightness(brightness, amount: amount), alpha: alpha).cgColor
    }
}

public extension NSView {
    func snapshotBitmap(in region: CGRect) -> NSBitmapImageRep? {
        guard let rep = bitmapImageRepForCachingDisplay(in: region) else { return nil }
        cacheDisplay(in: region, to: rep)
        return rep
    }

    func snapshot(in region: CGRect) -> NSImage? {
        guard let rep = snapshotBitmap(in: region) else { return nil }
        let image = NSImage(size: region.size)
        image.addRepresentation(rep)
        return image
    }

    func snapshotLayers() -> CGImage? {
        guard let layer else { return nil }
        let scale = backingScaleFactor
        let size = CGSize(width: (bounds.width * scale).rounded() / scale, height: (bounds.height * scale).rounded() / scale)
        return LoomRaster.image(in: CGRect(origin: .zero, size: size), scale: scale) { context in
            displayLayersForSnapshot()
            layer.render(in: context)
        }
    }

    private func displayLayersForSnapshot() {
        layer?.setNeedsDisplay()
        layer?.displayIfNeeded()
        subviews.forEach { $0.displayLayersForSnapshot() }
    }

    var backingScaleFactor: CGFloat {
        window == nil ? System.backingScale : convertToBacking(CGSize(width: 1, height: 1)).width
    }

    var background: CGColor {
        get {
            if let view = self as? LoomBackgroundColorView {
                return view.backgroundColor
            }
            return layer?.backgroundColor ?? .white
        }
        set {
            if let view = self as? LoomBackgroundColorView {
                view.backgroundColor = newValue
            } else {
                layer?.backgroundColor = newValue
            }
        }
    }
}
