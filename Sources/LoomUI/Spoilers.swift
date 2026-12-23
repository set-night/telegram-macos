import LoomCore
import LoomGeometry

public final class LoomMediaDustLayer: LoomEmitterLayer {
    public typealias Mode = LoomMediaDust.Mode

    public static let outset = LoomMediaDust.outset

    private let holes = LoomPathLayer()
    private var state: LoomMediaDustState
    private var playback = MediaDustPlayback()
    public var mode: Mode { state.mode }
    public var revealed: Bool { playback.revealed }
    public var windowFrozen: Bool {
        get { playback.windowFrozen }
        set { if playback.freezeWindow(newValue) { updatePlayback() } }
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
        guard let next = state.layout(in: bounds, from: frame) else { return }
        let size = next.frame.size
        frame = next.frame
        emitterSize = size
        emitterPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        SpoilerDust.birthRate(SpoilerDustPlan.mediaBirthRate(size: size, density: Float(LoomMediaDust.density(mode)), cap: cap, lifetime: Float(LoomMediaDust.lifetime)), on: self)
        guard mode == .moving else { return }
        holes.frame = CGRect(origin: .zero, size: size)
        SpoilerDust.pull(self, over: size)
        guard next.startsWandering else { return }
        var random = SystemRandomNumberGenerator()
        for path in LoomDustWander.paths {
            SpoilerDust.wander(self, along: path, through: MediaDustWander.positions(in: size, share: path.margin, using: &random))
        }
    }

    public func cut(_ rects: [(CGRect, CGFloat)]) {
        guard let next = state.cut(rects, in: bounds.size) else { return }
        let path = CGMutablePath()
        path.addRect(CGRect(origin: .zero, size: bounds.size))
        for hole in next { path.addRoundedRect(in: hole.rect, cornerWidth: hole.radius, cornerHeight: hole.radius) }
        holes.path = path
    }

    public func setRevealed(_ revealed: Bool, animated: Bool) {
        let change = playback.setRevealed(revealed, animated: animated)
        if change != .none { removeAnimation(forKey: "opacity") }
        switch change {
        case .none:
            break
        case let .cut(opacity):
            self.opacity = opacity
            updatePlayback()
        case let .fadeOut(duration, stopsAfter):
            let generation = playback.generation
            SpoilerDust.fade(self, from: (presentation() ?? self).opacity, to: 0, duration: duration, curve: .linear)
            LoomMediaDustLayer.scheduleRevealFreeze(stopsAfter) { [weak self] in
                guard let self, self.playback.fadeEnded(generation) else { return }
                self.updatePlayback()
            }
        case let .fadeIn(duration):
            updatePlayback()
            SpoilerDust.fade(self, from: (presentation() ?? self).opacity, to: 1, duration: duration, curve: .linear)
        }
    }

    static var scheduleRevealFreeze: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func updatePlayback() {
        SpoilerDust.freeze(self, playback.frozen)
    }
}
