import Foundation

public struct LoomCheckboxTimeline {
    public struct Pose: Equatable {
        public var opacity: Double
        public var scale: Double

        public init(opacity: Double, scale: Double) {
            self.opacity = opacity
            self.scale = scale
        }

        static func resting(_ on: Bool) -> Pose { Pose(opacity: on ? 1 : 0, scale: on ? 1 : Double(LoomCheckboxMotionPlan.hiddenScale)) }
    }

    private static let fade = LoomCurve(kind: .timing("easeOut"), duration: LoomCheckboxMotionPlan.fadeDuration, delay: 0)
    private static let bounce: LoomCurve = {
        let mass = Double(LoomCheckboxMotionPlan.mass), stiffness = Double(LoomCheckboxMotionPlan.stiffness), damping = Double(LoomCheckboxMotionPlan.damping)
        let settling = LoomCurve.settling(mass: mass, stiffness: stiffness, damping: damping)
        return LoomCurve(kind: .spring(mass: mass, stiffness: stiffness, damping: damping, springDuration: settling), duration: LoomCheckboxMotionPlan.scaleDuration, delay: 0)
    }()

    private var isSelected = false
    private var isShown = false
    private var from: (pose: Pose, time: Double)?

    public init() {}

    public mutating func select(_ on: Bool, at time: Double) {
        let shown = pose(at: time)
        if on != isSelected { from = isShown ? (shown, time) : nil }
        isSelected = on
        isShown = true
    }

    public func pose(at time: Double) -> Pose {
        let target = Pose.resting(isSelected)
        guard let from, isRunning(at: time) else { return target }
        func blend(_ a: Double, _ b: Double, _ curve: LoomCurve) -> Double { a + (b - a) * curve.progress(at: time - from.time) }
        return Pose(opacity: blend(from.pose.opacity, target.opacity, LoomCheckboxTimeline.fade), scale: blend(from.pose.scale, target.scale, LoomCheckboxTimeline.bounce))
    }

    public func isRunning(at time: Double) -> Bool {
        from.map { time - $0.time < max(LoomCheckboxMotionPlan.fadeDuration, LoomCheckboxMotionPlan.scaleDuration) } ?? false
    }
}
