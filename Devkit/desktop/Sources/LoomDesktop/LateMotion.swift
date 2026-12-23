import Foundation
import LoomCore

struct LateTrack<Value: Blended> {
    private struct Step {
        let from: Value
        var to: Value
        let time: Double
        let curve: LoomCurve

        var end: Double { time + curve.delay + curve.duration }
    }

    private var steps: [Step] = []

    var runs: Bool { !steps.isEmpty }

    mutating func follow(_ track: Track<Value>, lag: Double, longest: Double, at time: Double) -> Value? {
        remember(track)
        while steps.count > 1, steps[1].time <= time - longest { steps.removeFirst() }
        guard let last = steps.last else { return nil }
        if last.end <= time - longest { steps.removeAll() }
        let then = time - lag
        guard then < last.end else { return nil }
        guard let step = steps.last(where: { $0.time <= then }) else { return steps[0].from }
        return step.from.blended(step.to, step.curve.progress(at: then - step.time))
    }

    private mutating func remember(_ track: Track<Value>) {
        let latest = track.start.map { Step(from: $0.value, to: track.target, time: $0.time, curve: $0.curve) }
        if let last = steps.last, latest == nil || latest?.time == last.time {
            if last.to == track.target {
                steps[steps.count - 1].to = track.target
                return
            }
            guard latest != nil else { return steps.removeAll() }
            steps.removeLast()
        }
        if let latest { steps.append(latest) }
    }
}

final class LateMotion {
    private(set) var longest = 0.0
    private var center = LateTrack<CGPoint>(), size = LateTrack<CGSize>(), padding = LateTrack<Insets>(), opacity = LateTrack<Double>(), turn = LateTrack<Turn>()
    private var radii = LateTrack<Radii>(), fill = LateTrack<Tone>(), border = LateTrack<Double>(), edge = LateTrack<Tone>()

    var runs: Bool { center.runs || size.runs || padding.runs || opacity.runs || turn.runs || radii.runs || fill.runs || border.runs || edge.runs }

    func show(_ motion: Animations.Motion, in look: inout Shown, lag: Double, at time: Double) -> Bool {
        longest = max(longest, lag)
        var runs = false
        func value<Value>(_ late: inout LateTrack<Value>, _ track: Track<Value>) -> Value? {
            let value = late.follow(track, lag: lag, longest: longest, at: time)
            if value != nil { runs = true }
            return value
        }
        let middle = value(&center, motion.center), extent = value(&size, motion.size)
        if middle != nil || extent != nil {
            let middle = middle ?? motion.center.target, extent = extent ?? motion.size.target
            look.frame = CGRect(x: middle.x - extent.width / 2, y: middle.y - extent.height / 2, width: extent.width, height: extent.height)
        }
        if let padding = value(&padding, motion.padding) { look.padding = padding }
        if let opacity = value(&opacity, motion.opacity) { look.opacity = max(0, min(1, opacity)) }
        if let turn = value(&turn, motion.turn) { look.turn = turn }
        if let radii = value(&radii, motion.radii) { look.radii = radii }
        if let fill = value(&fill, motion.fill) { look.fill = fill }
        if let border = value(&border, motion.border) { look.border = max(0, border) }
        if let edge = value(&edge, motion.edge) { look.edge = edge }
        return runs
    }
}

extension Animations.Motion {
    func late(_ look: inout Shown, by lag: Double, at time: Double) -> Bool {
        guard lag > 0 else { return false }
        let late = lateMotion ?? LateMotion()
        lateMotion = late
        return late.show(self, in: &look, lag: lag, at: time)
    }
}
