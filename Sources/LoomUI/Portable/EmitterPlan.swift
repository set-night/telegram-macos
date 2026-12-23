import LoomCore

enum LoomEmitterKind: Equatable {
    case cells, movingDust, stationaryDust

    init?(_ particles: Value, of e: Element, bounded: Bool) {
        func field(_ name: String) -> Value? { LoomSurfaceValues.field(particles, name) }
        let usesSpriteKit = e.kind == .particles && (e.style.image.hasSuffix(".sks") || field("engine")?.text == "spritekit")
        guard particles != .null || e.kind == .particles, bounded || !usesSpriteKit else { return nil }
        self = field("style")?.text != "spoiler" ? .cells : field("stationary")?.isTruthy == true ? .stationaryDust : .movingDust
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
