import Foundation
import LoomGeometry

public enum LoomMediaDust {
    public enum Mode: Equatable {
        case moving
        case stationary
    }

    public struct Hole: Equatable {
        public let rect: CGRect
        public let radius: CGFloat
    }

    public static let outset: CGFloat = 20
    public static let lifetime = 8
    public static let growth = 0.05
    public static let attractorRadius = 35

    public static func emitter(_ mode: Mode) -> LoomDustEmitter {
        typealias Setting = LoomDustEmitter.Setting
        let attractors = LoomDustWander.paths.map { path in
            LoomDustEmitter.Behavior(type: "simpleAttractor", settings: [
                Setting("name", .text(path.attractor)), Setting("falloff", .whole(20)), Setting("radius", .whole(attractorRadius)),
                Setting("stiffness", .whole(5)), Setting("position", .point(.zero))
            ])
        }
        let grow = LoomDustEmitter.Behavior(type: "valueOverLife", settings: [
            Setting("keyPath", .text("scale")), Setting("values", .numbers([0, LoomDustEmitter.speck.scale])), Setting("locations", .numbers([0, growth]))
        ])
        let moves = mode == .moving
        return LoomDustEmitter(
            lifetime: Double(lifetime), speedRange: 0, mass: 1, massRange: 0.01, shape: "rectangle",
            behaviors: (moves ? attractors + [LoomDustEmitter.finger] : []) + [LoomDustEmitter.twinkle(times: lifetime), grow],
            tuning: moves ? LoomDustEmitter.restingFinger : [])
    }

    public static func frame(_ bounds: CGRect, _ mode: Mode) -> CGRect {
        let outset = mode == .stationary ? 0 : outset
        return bounds.insetBy(dx: -outset, dy: -outset)
    }

    public static func births<Rate: BinaryFloatingPoint>(area: Rate, _ mode: Mode, particles: Rate?) -> Rate {
        LoomDustEmitter.births(area: area, density: mode == .stationary ? 0.016 : 0.02, most: particles.map { $0 / Rate(lifetime) })
    }

    public static func holes(_ rects: [(CGRect, CGFloat)]) -> [Hole] {
        rects.compactMap { rect, corner in
            guard rect.width > 0, rect.height > 0 else { return nil }
            return Hole(rect: rect.offsetBy(dx: outset, dy: outset), radius: min(corner, rect.width / 2, rect.height / 2))
        }
    }
}

public struct LoomDustWander: Equatable {
    public static let paths = [LoomDustWander(attractor: "randomAttractor0", margin: 0.2), LoomDustWander(attractor: "randomAttractor1", margin: 0.1)]
    public static let duration = 3.0
    public static let falloff = (from: -20.0, to: 60.0, duration: 2.0)

    public let attractor: String
    public let margin: CGFloat
}

public struct LoomMediaDustState {
    public struct Layout: Equatable {
        public let frame: CGRect
        public let births: Float
        public let startsWandering: Bool
    }

    public let mode: LoomMediaDust.Mode
    private var wanders = false
    private var cut: (size: CGSize, holes: [LoomMediaDust.Hole])?

    public init(mode: LoomMediaDust.Mode) { self.mode = mode }

    public mutating func layout(in bounds: CGRect, from current: CGRect, particles: Float?) -> Layout? {
        let frame = LoomMediaDust.frame(bounds, mode)
        guard frame != current else { return nil }
        let starts = mode == .moving && !wanders && frame.width > 0
        if starts { wanders = true }
        cut = nil
        return Layout(frame: frame, births: LoomMediaDust.births(area: Float(frame.width * frame.height), mode, particles: particles), startsWandering: starts)
    }

    public mutating func cut(_ rects: [(CGRect, CGFloat)], in size: CGSize) -> [LoomMediaDust.Hole]? {
        let holes = LoomMediaDust.holes(rects)
        if let cut, cut.size == size, cut.holes == holes { return nil }
        cut = (size, holes)
        return holes
    }
}
