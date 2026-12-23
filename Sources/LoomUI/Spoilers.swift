import LoomCore
import LoomGeometry

public final class LoomMediaDustLayer: LoomEmitterLayer {
    public typealias Mode = LoomMediaDust.Mode

    public static let outset = LoomMediaDust.outset
    static let revealDuration = LoomMediaDust.revealDuration
    static let hideDuration = LoomMediaDust.hideDuration

    private let holes = LoomPathLayer()
    private var state: LoomMediaDustState
    public var mode: Mode { state.mode }
    public var revealed: Bool { state.revealed }
    public var windowFrozen: Bool {
        get { state.windowFrozen }
        set {
            guard state.windowFrozen != newValue else { return }
            state.windowFrozen = newValue
            updatePlayback()
        }
    }

    public init(mode: Mode) {
        state = LoomMediaDustState(mode: mode)
        super.init()
        SpoilerDust.install(LoomMediaDust.emitter(mode), on: self, color: LoomTheme.rgb(0xFFFFFF, 0))
        guard mode == .moving else { return }
        holes.fillRule = .evenOdd
        mask = holes
    }

    public override init(layer: Any) {
        state = LoomMediaDustState(mode: (layer as? LoomMediaDustLayer)?.mode ?? .moving)
        super.init(layer: layer)
    }

    public required init?(coder: NSCoder) { fatalError() }

    public func layout(in bounds: CGRect, particles cap: Float?) {
        guard let next = state.layout(in: bounds, from: frame, particles: cap) else { return }
        let size = next.frame.size
        frame = next.frame
        emitterSize = size
        emitterPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        SpoilerDust.birthRate(next.births, on: self)
        guard mode == .moving else { return }
        holes.frame = CGRect(origin: .zero, size: size)
        SpoilerDust.pull(self, over: size)
        if next.startsWandering { SpoilerDust.wander(self, in: size) }
    }

    public func cut(_ rects: [(CGRect, CGFloat)]) {
        guard let next = state.cut(rects, in: bounds.size) else { return }
        let path = CGMutablePath()
        path.addRect(CGRect(origin: .zero, size: bounds.size))
        for hole in next { path.addRoundedRect(in: hole.rect, cornerWidth: hole.radius, cornerHeight: hole.radius) }
        holes.path = path
    }

    public func setRevealed(_ revealed: Bool, animated: Bool) {
        guard let fade = state.reveal(revealed, animated: animated) else { return }
        removeAnimation(forKey: "opacity")
        if fade.duration == 0 { opacity = fade.opacity }
        updatePlayback()
        guard fade.duration > 0 else { return }
        SpoilerDust.fade(self, from: (presentation() ?? self).opacity, to: fade.opacity, duration: fade.duration, curve: .linear)
        guard let freeze = fade.freeze else { return }
        LoomMediaDustLayer.scheduleRevealFreeze(freeze.delay) { [weak self] in
            guard let self, self.state.finish(freeze) else { return }
            self.updatePlayback()
        }
    }

    static var scheduleRevealFreeze: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func updatePlayback() {
        SpoilerDust.freeze(self, state.isFrozen)
    }
}
