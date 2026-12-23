import AppKit
import LoomCore
@_exported import QuartzCore

extension NSResponder: LoomFocusTarget {}
extension NSView: LoomHost {
    public var childHosts: [LoomHost] { subviews }
}
extension NSWindow: LoomHostWindow {
    public var focusTarget: LoomFocusTarget? { firstResponder }
}
extension CALayer: LoomHostLayer {}

public enum LoomColorPickerPalette {
    private static func deviceColor(_ value: UInt32, alpha: CGFloat) -> NSColor {
        NSColor(deviceRed: CGFloat((value >> 16) & 0xff) / 255, green: CGFloat((value >> 8) & 0xff) / 255, blue: CGFloat(value & 0xff) / 255, alpha: alpha)
    }

    public static func rgb(_ value: UInt32, alpha: CGFloat) -> CGColor {
        deviceColor(value, alpha: alpha).cgColor
    }

    public static func background(_ brightness: CGFloat) -> CGColor {
        NSColor(white: brightness, alpha: 1).cgColor
    }

    public static var white: CGColor { NSColor.white.cgColor }
    public static var black: CGColor { NSColor.black.cgColor }
    public static var clear: CGColor { NSColor.clear.cgColor }
}

public enum LoomMotionPreferences {
    public static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

extension NSImage: LoomPictureSource {
    package func picture(in rect: inout CGRect) -> CGImage? { cgImage(forProposedRect: &rect, context: nil, hints: nil) }

    public var _cgImage: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }
}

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

public extension MTLDevice {
    var loomUnifiedMemory: Bool {
        if #available(macOS 10.15, *) { return hasUnifiedMemory }
        return false
    }
}

extension MTLCommandBuffer {
    package var loomGPUSeconds: Double {
        guard #available(macOS 10.15, *) else { return 0 }
        return gpuEndTime - gpuStartTime
    }
}

public extension LoomHost {
    var appKitView: NSView? { self as? NSView }
}

public extension LoomHostLayer {
    var appKitLayer: CALayer? { self as? CALayer }
}

public extension Element {
    var appKitLayer: CALayer? { renderObject as? CALayer }
}

public extension NSWindow {
    @_disfavoredOverload @discardableResult
    func makeFirstResponder(_ target: LoomFocusTarget?) -> Bool { makeFirstResponder(target as? NSResponder) }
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

    package func displayLayersForSnapshot() {
        layer?.setNeedsDisplay()
        layer?.displayIfNeeded()
        subviews.forEach { $0.displayLayersForSnapshot() }
    }
}

public final class LoomOffscreenWindow {
    private let window: NSWindow

    public init(size: CGSize) {
        NSApplication.shared.setActivationPolicy(.accessory)
        window = NSWindow(contentRect: CGRect(x: -12000, y: -12000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
    }

    public func show() { window.orderFrontRegardless() }
    public func close() { window.close() }

    public func host(_ view: LoomHost?, size: CGSize? = nil) {
        if let size { window.setContentSize(size) }
        window.contentView = view?.appKitView
    }
}

public enum LoomGrabCursor {
    public static func push() { NSCursor.closedHand.push() }
    public static func pop() { NSCursor.pop() }
}

public final class LoomSystemHapticPerformer: LoomHapticPerformer {
    public init() {}

    public func perform(_ kind: LoomHapticKind, timing: LoomHapticTiming) {
        NSHapticFeedbackManager.defaultPerformer.perform(kind.feedbackPattern, performanceTime: timing.performanceTime)
    }
}

private extension LoomHapticKind {
    var feedbackPattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .generic: return .generic
        case .alignment: return .alignment
        case .levelChange: return .levelChange
        }
    }
}

private extension LoomHapticTiming {
    var performanceTime: NSHapticFeedbackManager.PerformanceTime {
        switch self {
        case .now: return .now
        case .drawCompleted: return .drawCompleted
        }
    }
}

package enum LoomApplicationActivity {
    package static var isActive: Bool { NSApplication.shared.isActive }
}
