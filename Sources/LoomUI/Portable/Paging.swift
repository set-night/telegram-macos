import Foundation

protocol LoomPagingPhase: OptionSet where Element == Self {
    static var mayBegin: Self { get }
    static var began: Self { get }
    static var ended: Self { get }
    static var cancelled: Self { get }
}

protocol LoomPagingInput {
    associatedtype Phase: LoomPagingPhase
    var phase: Phase { get }
    var momentumPhase: Phase { get }
    var scrollingDeltaX: CGFloat { get }
    var scrollingDeltaY: CGFloat { get }
    var timestamp: TimeInterval { get }
    var pagingScrollInverted: Bool { get }
}

struct LoomPaging {
    enum Step {
        case none
        case begin(CGFloat)
        case track(CGFloat)
        case cancel
        case release(velocity: CGFloat)
    }

    private enum Axis { case undecided, horizontal, vertical }

    private struct Gesture {
        var axis: Axis = .undecided
        var beganPassedThrough = false
        var samples: [(timestamp: TimeInterval, delta: CGFloat)] = []
    }

    static let settleDuration: TimeInterval = 0.4
    static let velocityWindow: TimeInterval = 0.1
    static let switchVelocity: CGFloat = 180
    static let switchFraction: CGFloat = 0.35

    private var gesture: Gesture?
    private var swallowsMomentum = false

    var isPaging: Bool { gesture?.axis == .horizontal }

    mutating func reset() {
        gesture = nil
        swallowsMomentum = false
    }

    static func fingerDelta(_ event: some LoomPagingInput) -> CGFloat {
        event.pagingScrollInverted ? event.scrollingDeltaX : -event.scrollingDeltaX
    }

    mutating func handle(_ event: some LoomPagingInput, rightToLeft: Bool, canBegin: (CGFloat) -> Bool) -> (consumed: Bool, step: Step) {
        if !event.momentumPhase.isEmpty {
            guard swallowsMomentum else { return (false, .none) }
            if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) { swallowsMomentum = false }
            return (true, .none)
        }
        let phase = event.phase
        if phase.isEmpty { return (false, .none) }
        if phase.contains(.mayBegin) || phase.contains(.began) {
            swallowsMomentum = false
            gesture = Gesture()
        }
        guard let axis = gesture?.axis else { return (false, .none) }
        let isEnd = phase.contains(.ended) || phase.contains(.cancelled)
        let sign: CGFloat = rightToLeft ? -1 : 1
        switch axis {
        case .undecided:
            if isEnd {
                gesture = nil
                return (false, .none)
            }
            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            if dx == 0 && dy == 0 {
                if phase.contains(.began) { gesture?.beganPassedThrough = true }
                return (false, .none)
            }
            let delta = LoomPaging.fingerDelta(event)
            if abs(dx) > abs(dy), canBegin(delta * sign) {
                gesture?.axis = .horizontal
                gesture?.samples.append((event.timestamp, delta))
                return (true, .begin(delta * sign))
            }
            gesture?.axis = .vertical
            return (false, .none)
        case .vertical:
            if isEnd { gesture = nil }
            return (false, .none)
        case .horizontal:
            if isEnd, let current = gesture {
                gesture = nil
                swallowsMomentum = true
                let consumed = !current.beganPassedThrough
                if phase.contains(.cancelled) { return (consumed, .cancel) }
                let velocity = LoomPaging.velocity(at: event.timestamp, samples: current.samples)
                return (consumed, .release(velocity: velocity * sign))
            }
            let delta = LoomPaging.fingerDelta(event)
            gesture?.samples.append((event.timestamp, delta))
            return (true, .track(delta * sign))
        }
    }

    static func velocity(at timestamp: TimeInterval, samples: [(timestamp: TimeInterval, delta: CGFloat)]) -> CGFloat {
        let recent = samples.filter { timestamp - $0.timestamp <= velocityWindow }
        guard let first = recent.first else { return 0 }
        let span = max(CGFloat(timestamp - first.timestamp), 1.0 / 60.0)
        return recent.reduce(0) { $0 + $1.delta } / span
    }

    static func pageOrigin(_ index: Int, selected: Int, offset: CGFloat, width: CGFloat, rightToLeft: Bool) -> CGFloat {
        let slot = CGFloat(max(-1, min(1, index - selected)))
        let x = slot * width + offset
        return rightToLeft ? -x : x
    }

    static func position(selected: Int, offset: CGFloat, width: CGFloat) -> CGFloat {
        CGFloat(selected) - offset / width
    }

    static func offset(_ offset: CGFloat, adding delta: CGFloat, selected: Int, count: Int, width: CGFloat) -> CGFloat {
        let minOffset: CGFloat = selected == count - 1 ? 0 : -width
        let maxOffset: CGFloat = selected == 0 ? 0 : width
        return min(max(offset + delta, minOffset), maxOffset)
    }

    static func neighbor(of selected: Int, offset: CGFloat) -> Int? {
        offset > 0 ? selected - 1 : (offset < 0 ? selected + 1 : nil)
    }

    static func target(selected: Int, offset: CGFloat, width: CGFloat, velocity: CGFloat) -> Int {
        guard offset != 0 else { return selected }
        let neighbor = offset > 0 ? selected - 1 : selected + 1
        if abs(velocity) > switchVelocity {
            return (velocity > 0) == (offset > 0) ? neighbor : selected
        }
        return abs(offset) > width * switchFraction ? neighbor : selected
    }
}
