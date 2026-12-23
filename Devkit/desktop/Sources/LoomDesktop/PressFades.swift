import Foundation
import LoomCore

struct PressFades {
    private struct Fade {
        weak var element: Element?
        let from: Double
        let to: Double
        let start: Double

        var duration: Double { to < 1 ? PressFades.pressing : PressFades.releasing }

        func opacity(at time: Double) -> Double { !isRunning(at: time) ? to : from + (to - from) * PressFades.curve.value(at: (time - start) / duration) }

        func isRunning(at time: Double) -> Bool { !PressFades.areInstant && time - start < duration }
    }

    static let pressing = 0.05
    static let releasing = 0.2
    static var areInstant = false
    private static let curve = LoomTimingCurve(.named("default"))

    private var fades: [Fade] = []

    mutating func removeSettled(at time: Double) {
        fades.removeAll { $0.element == nil || $0.to == 1 && !$0.isRunning(at: time) }
    }

    mutating func opacity(_ e: Element, to target: Double, since start: Double, at time: Double) -> (value: Double, isRunning: Bool) {
        let index = fades.firstIndex { $0.element === e }
        guard index != nil || target != 1 else { return (1, false) }
        var fade = index.map { fades[$0] } ?? Fade(element: e, from: 1, to: 1, start: start)
        if fade.to != target {
            fade = Fade(element: e, from: fade.opacity(at: start), to: target, start: start)
            if let index { fades[index] = fade } else { fades.append(fade) }
        }
        return (fade.opacity(at: time), fade.isRunning(at: time))
    }

    var isEmpty: Bool { fades.isEmpty }
}
