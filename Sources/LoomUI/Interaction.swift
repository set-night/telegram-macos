import LoomCore
import LoomGeometry

public protocol LoomInteractionSnapshotSource: AnyObject {
    var interactionSnapshot: CGImage? { get }
}

public extension LoomView {
    internal static func interactionCornerRadius(_ e: Element, frame: CGRect) -> CGFloat {
        LoomInteractionRules.cornerRadius(e.style, layer: e.interactionLayer?.cornerRadius ?? 0, size: frame.size)
    }

    internal func dropInteractionProxy(id: String) {
        guard let proxy = interactionProxies[id], LoomInteractionRules.canDrop(isHeld: proxy.isHeld, isHidden: interactionHidden.contains(id)) else { return }
        proxy.host = nil
        proxy.removeFromSuperview()
        interactionProxies[id] = nil
    }

    internal func pruneDetachedInteractionProxies() {
        guard !interactionProxies.isEmpty else { return }
        let live = LoomInteractionRules.liveIDs(under: runtime.root, among: Set(interactionProxies.keys))
        for id in Array(interactionProxies.keys) where !live.contains(id) { dropInteractionProxy(id: id) }
    }

    func setInteractionHidden(_ hidden: Bool, id: String) {
        invalidateRenderedText()
        concealInteraction(hidden, id: id)
        if !hidden, let proxy = interactionProxies[id] {
            proxy.host = nil
            proxy.removeFromSuperview()
            interactionProxies[id] = nil
        }
        concealInteractionLayer(hidden, id: id)
    }

    internal func setInteractionHeld(_ held: Bool, id: String) {
        invalidateRenderedText()
        concealInteraction(held, id: id)
        concealInteractionLayer(held, id: id)
    }

    private func concealInteraction(_ hidden: Bool, id: String) {
        var ids: Set<String> = []
        swap(&ids, &interactionHidden)
        LoomInteractionRules.conceal(id, hidden, in: &ids)
        swap(&ids, &interactionHidden)
    }

    private func concealInteractionLayer(_ hidden: Bool, id: String) {
        guard let layer = element(id: id)?.interactionLayer, layer.isHidden != hidden else { return }
        LoomLayerTransaction.still { layer.isHidden = hidden }
    }

    func snapshot(id: String) -> CGImage? {
        guard let e = element(id: id) else { return nil }
        if let source = (e.renderObject as? LoomLayer)?.hosted as? LoomInteractionSnapshotSource {
            return source.interactionSnapshot
        }
        if let layer = e.interactionLayer, layer.sublayers?.isEmpty ?? true, let contents = layer.contents, CFGetTypeID(contents as CFTypeRef) == CGImage.typeID {
            return (contents as! CGImage)
        }
        let frame = rect(of: e)
        let scale = window?.loomRasterScale ?? 2
        guard let (width, height) = LoomInteractionRules.pixels(frame.size, scale: scale), let root = layer else { return nil }
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: LoomBitmap.rowBytes(width), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: frame.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.translateBy(x: -frame.minX, y: -frame.minY)
        let hiddenLayer = e.interactionLayer
        let wasHidden = hiddenLayer?.isHidden ?? false
        if wasHidden { hiddenLayer?.isHidden = false }
        root.render(in: ctx)
        if wasHidden { hiddenLayer?.isHidden = true }
        return ctx.makeImage()
    }

    internal func applyInteractionHidden() {
        for id in interactionHidden {
            guard let layer = element(id: id)?.interactionLayer, !layer.isHidden else { continue }
            layer.isHidden = true
        }
    }
}
