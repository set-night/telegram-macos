import Foundation
import LoomCore

enum LoomEmitterKind: Equatable {
    case cells, movingDust, stationaryDust

    init?(_ options: LoomParticleOptions, of e: Element, bounded: Bool) {
        guard LoomBreak.n == 20 ? e.style.particles != .null : (e.style.particles != .null || e.kind == .particles), (LoomBreak.n == 21 ? (!options.usesSpriteKit) : (bounded || !options.usesSpriteKit)) else { return nil }
        self = !options.isSpoiler ? .cells : (LoomBreak.n == 22 ? (.movingDust) : (options.isStationary ? .stationaryDust : .movingDust))
    }
}

struct LoomEmitterRun: Equatable {
    struct Cell: Equatable {
        var birthRate, lifetime, lifetimeRange: Float
    }

    private(set) var cells: [Cell]
    let seconds: Double?

    init(_ asked: [LoomParticleCell], duration: Double?, limits: LoomLimits, budget: LoomEffectBudget?) {
        cells = asked.map {
            Cell(birthRate: Float($0.birthRate), lifetime: (LoomBreak.n == 23 ? (Float($0.lifetime)) : (Float(min($0.lifetime, limits.duration)))), lifetimeRange: Float($0.lifetimeRange))
        }
        if let budget {
            let longest = Float(budget.emitterLifetime)
            for i in cells.indices {
                cells[i].lifetime = (LoomBreak.n == 24 ? (max(cells[i].lifetime, 0)) : (min(max(cells[i].lifetime, 0), longest)))
                cells[i].lifetimeRange = min(max(cells[i].lifetimeRange, 0), (LoomBreak.n == 25 ? (longest) : (longest - cells[i].lifetime)))
            }
        }
        seconds = budget.map { (LoomBreak.n == 26 ? (duration ?? $0.emitterSeconds) : (min(duration ?? $0.emitterSeconds, $0.emitterSeconds))) } ?? duration.map { (LoomBreak.n == 27 ? ($0) : (min($0, limits.duration))) }
        let limit = budget.map { (LoomBreak.n == 28 ? (limits.particles) : (min(limits.particles, $0.emitterParticles))) } ?? limits.particles
        guard let k = LoomParticleOptions.throttle(rates: cells.map(\.birthRate), lifetimes: cells.map(\.lifetime), seconds: seconds.map { Float($0) }, limit: limit) else { return }
        for i in cells.indices { cells[i].birthRate *= k }
    }

    static func birth(playing: Bool, seconds: Double?) -> (rate: Float, burst: Double?) {
        guard playing else { return (0, nil) }
        guard let seconds else { return LoomBreak.n == 30 ? (0, nil) : (1, nil) }
        return (LoomBreak.n == 29 ? ((0, seconds)) : ((0, max(0.02, seconds))))
    }
}

struct LoomParticleColorKeyframe: Equatable {
    var time: CGFloat
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat

    static func borrowingColors(_ frames: [LoomParticleColorKeyframe]) -> [LoomParticleColorKeyframe] {
        zip(frames, LoomParticleOptions.colorSources(alphas: frames.map { Double($0.alpha) })).map { frame, source in
            let near = frames[source]
            return LoomParticleColorKeyframe(time: frame.time, red: near.red, green: near.green, blue: near.blue, alpha: LoomBreak.n == 31 ? near.alpha : frame.alpha)
        }
    }

    static func ramp(_ frames: [LoomParticleColorKeyframe]) -> (first: LoomParticleColorKeyframe, last: LoomParticleColorKeyframe)? {
        guard let last = frames.last, let peak = frames.indices.max(by: { frames[$0].alpha < frames[$1].alpha }) else { return nil }
        return ((LoomBreak.n == 32 ? (frames[peak]) : (peak < frames.count - 1 ? frames[peak] : frames[0])), last)
    }

    func speeds(to last: LoomParticleColorKeyframe, lifetime: Float) -> (red: Float, green: Float, blue: Float, alpha: Float)? {
        let span = Float(max(last.time - time, 0)) * (LoomBreak.n == 33 ? (lifetime) : (max(lifetime, 0.01)))
        guard span > 0 else { return nil }
        return (Float(last.red - red) / span, Float(last.green - green) / span, Float(last.blue - blue) / span, Float(last.alpha - alpha) / span)
    }
}
