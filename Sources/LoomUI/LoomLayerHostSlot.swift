import Foundation
import LoomGeometry
import LoomCore

public final class LoomLayerHostSlot: LoomHostedMotionLayer, LoomHostedHitShape {
    public typealias Plane = LoomLayerHostPlane

    private var state: LoomLayerHostSlotState
    public let layer = LoomLayerHostSlot.makeLayer()
    public var probe: String?
    public var onChange: (() -> Void)?
    public var plane: Plane { state.plane }
    public var name: String { state.name }
    public var isShown: Bool { state.isShown }
    public var scale: CGFloat { state.scale }

    public weak var host: LoomLayerHost? {
        didSet {
            guard host !== oldValue else { return }
            if let oldValue { release(oldValue) }
            if state.leadsForeground { host?.foregroundSlot = self }
            if let scale = state.scaleForNewHost { host?.scale = scale }
            place()
        }
    }

    public var hostFrame: CGRect? {
        get { state.hostFrame }
        set { if state.setHostFrame(newValue) { place() } }
    }

    public init(plane: Plane, name: String) {
        state = LoomLayerHostSlotState(plane: plane, name: name)
    }

    public func update(_ element: Element, size: CGSize, scale: CGFloat, space: CGColorSpace, theme: LoomTheme) {
        guard state.setScale(scale) else { return }
        if state.sharesScale { host?.scale = scale }
        onChange?()
    }

    public func resize(to size: CGSize, curve: LoomCurve?) {
        LoomCurve.place(layer, in: CGRect(origin: .zero, size: size), curve: nil)
        place()
        onChange?()
    }

    public func setShown(_ shown: Bool) {
        guard state.setShown(shown) else { return }
        onChange?()
    }

    public func takesPointer(at point: CGPoint) -> Bool {
        guard let probe, let host, let local = hostPoint(point),
              host.handle(probe, state.arguments(at: local)) else { return false }
        return host.value(of: probe) == .bool(true)
    }

    public func hostPoint(_ point: CGPoint) -> CGPoint? {
        guard let host, host.layer.superlayer != nil, layer.superlayer != nil else { return nil }
        return host.layer.convert(point, from: layer)
    }

    @discardableResult
    public func deliver(_ handler: String, at point: CGPoint, _ arguments: [Value] = []) -> Bool {
        guard let host, let local = hostPoint(point) else { return false }
        return host.handle(handler, state.arguments(at: local, arguments, time: Self.eventTime))
    }

    func align() {
        guard state.leadsForeground, let host, host.foreground.superlayer === layer, host.layer.superlayer != nil else { return }
        let origin = layer.convert(CGPoint.zero, from: host.layer)
        guard host.foreground.position != origin else { return }
        LoomLayerTransaction.still { host.foreground.position = origin }
    }

    private func place() {
        guard let host else { return }
        switch state.mount(in: layer.bounds.size) {
        case let .content(frame):
            LoomLayerTransaction.still {
                if host.layer.superlayer !== layer { layer.addSublayer(host.layer) }
                if host.layer.position != frame.origin { host.layer.position = frame.origin }
            }
            host.size = frame.size
            host.foregroundSlot?.align()
        case .foreground:
            if host.foreground.superlayer !== layer { layer.addSublayer(host.foreground) }
            align()
        case .none:
            break
        }
    }

    private func release(_ old: LoomLayerHost) {
        switch plane {
        case .content:
            if old.layer.superlayer === layer { old.layer.removeFromSuperlayer() }
        case .foreground:
            if old.foreground.superlayer === layer { old.foreground.removeFromSuperlayer() }
            if old.foregroundSlot === self { old.foregroundSlot = nil }
        case .pointer:
            break
        }
    }
}
