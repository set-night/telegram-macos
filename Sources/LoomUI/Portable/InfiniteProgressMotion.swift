import Foundation
import LoomCore
import LoomCoreAnimation

extension LoomProgressRing {
    init(size: CGSize, style: InfiniteProgressMotion.Style) { self.init(size: size, lineWidth: style.lineWidth, inset: style.inset) }
}

struct InfiniteProgressMotion {
    struct Style: Equatable {
        var progress: CGFloat?
        var lineWidth: CGFloat?
        var inset: CGFloat = 0

        init() {}

        init(progress: Double?, lineWidth: CGFloat?, inset: CGFloat) {
            self.progress = progress.map { CGFloat(max(0, min(1, $0))) }
            self.lineWidth = lineWidth
            self.inset = inset
        }
    }

    struct Sweep: Equatable {
        let from: CGFloat
        let to: CGFloat
        let begin: Double
        let duration: Double

        init(from: CGFloat, to: CGFloat, begin: Double) {
            self.from = from
            self.to = to
            self.begin = begin
            let growth = max(0, to - from)
            duration = 0.2 + (growth > 0.25 ? Double(min(0.45, 0.45 * ((growth - 0.25) * 5))) : 0)
        }

        func value(at time: Double) -> CGFloat {
            let t = min(1, max(0, (time - begin) / duration))
            return from + (to - from) * CGFloat(LoomAnimationTiming.bezier(0.42, 0, 0.58, 1, t))
        }
    }

    enum Change: Equatable { case none, started, updated }

    private(set) var style = Style()
    private(set) var isStarted = false
    private(set) var sweep: Sweep?

    mutating func apply(_ next: Style) -> Change {
        guard !isStarted || next != style else { return .none }
        defer { isStarted = true }
        style = next
        return isStarted ? .updated : .started
    }

    mutating func sweep(at time: Double, moving: Bool) -> Sweep? {
        let shown = sweep.map { moving ? $0.value(at: time) : $0.to } ?? 0
        sweep = style.progress.map { Sweep(from: shown, to: $0, begin: time) }
        return sweep
    }
}
