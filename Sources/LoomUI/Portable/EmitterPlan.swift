import LoomCore

enum LoomEmitterKind: Equatable {
    case cells, movingDust, stationaryDust

    init?(_ options: LoomParticleOptions, of e: Element, bounded: Bool) {
        guard e.style.particles != .null || e.kind == .particles, bounded || !options.usesSpriteKit else { return nil }
        self = !options.isSpoiler ? .cells : options.isStationary ? .stationaryDust : .movingDust
    }
}

struct LoomEmitterBirth: Equatable {
    let rate: Float
    let burst: Double?

    init(playing: Bool, seconds: Double?) {
        rate = playing && seconds == nil ? 1 : 0
        burst = playing ? seconds.map { max(0.02, $0) } : nil
    }
}
