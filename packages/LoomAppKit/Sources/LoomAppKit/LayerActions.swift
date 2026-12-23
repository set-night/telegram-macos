import AppKit
import LoomCore
import LoomUI
import Metal
import PlatformMac
import PlatformServices

@discardableResult
public func withoutLayerActions<Result>(unless animated: Bool = false, _ body: () -> Result) -> Result {
    Platform.current.compositor.begin(animated: animated)
    defer { Platform.current.compositor.commit() }
    return body()
}

public enum LayerBatch {
    public static func begin(actions: Bool = true) {
        CATransaction.begin()
        if !actions { CATransaction.setDisableActions(true) }
    }

    public static func commit() { CATransaction.commit() }
    public static func joinFrame() { CATransaction.setDisableActions(CATransaction.disableActions()) }
}

public extension CALayer {
    func dropStaleMoves() {
        let goals: [String: NSObject] = ["position": NSValue(point: position), "bounds": NSValue(rect: bounds), "bounds.size.height": NSNumber(value: Double(bounds.height))]
        for (key, goal) in goals {
            if let move = animation(forKey: key) as? CABasicAnimation, !move.isAdditive, let end = move.toValue as? NSObject, !end.isEqual(goal) { removeAnimation(forKey: key) }
        }
    }
}

public protocol LoomMetalTrackRenderer: AnyObject {
    associatedtype Frame
    var device: MTLDevice { get }
    var queue: MTLCommandQueue { get }
    func snapshot(_ source: MTLTexture) -> CGImage?
    func prepareCaption(_ label: LoomCoreTextBackend.Label, rect: CGRect, scale: CGFloat)
    func encode(_ frame: Frame, size: CGSize, scale: CGFloat, background: PlatformColor, texture: MTLTexture, command: MTLCommandBuffer, canvasSize: CGSize?, trackOrigin: CGPoint, drawsTrack: Bool, drawsAsh: Bool)
}

public final class LoomMetalTrack<Renderer: LoomMetalTrackRenderer> {
    private final class Slot: LoomHostedLayer {
        let layer: CALayer
        let resized: (CGSize) -> Void

        init(_ layer: CALayer, resized: @escaping (CGSize) -> Void) {
            self.layer = layer
            self.resized = resized
        }

        func update(_ element: Element, size: CGSize, scale: CGFloat, space: CGColorSpace, theme: LoomTheme) {
            resized(size)
        }
    }

    private let renderer: Renderer?
    private let track = CALayer()
    private let icon = CALayer()
    private let surface = CAMetalLayer()
    private let overlay = CAMetalLayer()
    private var texture: MTLTexture?

    public init(renderer: Renderer?) {
        self.renderer = renderer
        for layer in [surface, overlay] {
            layer.device = renderer?.device
            layer.pixelFormat = .bgra8Unorm
            layer.isOpaque = false
        }
        surface.framebufferOnly = false
        track.addSublayer(surface)
        icon.contentsGravity = .resizeAspect
        let actions = Dictionary(uniqueKeysWithValues: ["position", "bounds", "frame", "contents", "contentsScale", "opacity", "hidden"].map { ($0, NSNull() as CAAction) })
        for layer in [track, icon, surface, overlay] { layer.actions = actions }
    }

    public func trackSlot(_ resized: @escaping (CGSize) -> Void) -> LoomHostedLayer { Slot(track, resized: resized) }
    public func overlaySlot(_ resized: @escaping (CGSize) -> Void) -> LoomHostedLayer { Slot(overlay, resized: resized) }
    public func iconSlot(_ resized: @escaping (CGSize) -> Void) -> LoomHostedLayer { Slot(icon, resized: resized) }

    public func update(icon image: PlatformImage?, scale: CGFloat) {
        icon.contentsScale = scale
        icon.contents = image?.cgImage
        surface.frame = track.bounds
        for layer in [surface, overlay] {
            layer.contentsScale = scale
            layer.drawableSize = CGSize(width: layer.bounds.width * scale, height: layer.bounds.height * scale)
        }
    }

    public func setVisible(_ visible: Bool, fade: TimeInterval = 0) {
        guard (surface.opacity > 0) != visible else { return }
        let curve = fade > 0 ? LoomCurve(kind: .timing("linear"), duration: fade, delay: 0) : nil
        for layer in [surface, overlay] {
            LoomCurve.update(layer, properties: [.opacity], curve: curve) { layer.opacity = visible ? 1 : 0 }
        }
    }

    public func prepareCaption(_ caption: Element, relativeTo bounds: CGRect, in view: LoomView, scale: CGFloat) {
        caption.forEachDescendant { element in
            guard element.kind == .text,
                  let label = LoomCoreTextBackend.Label.spans(element.style.spans, font: element.style.font, color: element.effectiveForeground, theme: view.theme) else { return }
            let rect = view.rect(of: element)
            let local = CGRect(x: rect.minX - bounds.minX, y: bounds.maxY - rect.maxY, width: rect.width, height: rect.height)
            self.renderer?.prepareCaption(label, rect: local, scale: scale)
        }
    }

    public func draw(_ frame: Renderer.Frame, size: CGSize, scale: CGFloat, background: PlatformColor, overflow: CGFloat) -> Bool {
        guard let renderer, let drawable = surface.nextDrawable(), let command = renderer.queue.makeCommandBuffer() else { return false }
        renderer.encode(frame, size: size, scale: scale, background: background, texture: drawable.texture, command: command, canvasSize: nil, trackOrigin: CGPoint(x: 0, y: overflow), drawsTrack: true, drawsAsh: false)
        if let extra = overlay.nextDrawable() {
            let canvas = overlay.bounds.size
            let origin = track.convert(CGPoint(x: 0, y: overflow + size.height), to: overlay)
            renderer.encode(frame, size: size, scale: scale, background: background, texture: extra.texture, command: command, canvasSize: canvas, trackOrigin: CGPoint(x: origin.x, y: canvas.height - origin.y), drawsTrack: false, drawsAsh: true)
            command.present(extra)
        }
        command.present(drawable)
        command.commit()
        texture = drawable.texture
        return true
    }

    public func freeze(scale: CGFloat) -> Bool {
        let image = texture.flatMap { renderer?.snapshot($0) }
        surface.isHidden = true
        overlay.isHidden = true
        guard let image else { return false }
        track.contents = image
        track.contentsGravity = .resize
        track.contentsScale = scale
        return true
    }
}
