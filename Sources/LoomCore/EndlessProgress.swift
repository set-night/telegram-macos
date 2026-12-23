import Foundation

public struct LoomProgressRing: Equatable {
    public let center: CGPoint
    public let radius: CGFloat
    public let lineWidth: CGFloat

    public init(size: CGSize, lineWidth wanted: CGFloat?, inset: CGFloat) {
        lineWidth = wanted ?? max(1.6, 2.25 * (size.width / 50))
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        radius = max(0, (size.width - lineWidth - (wanted == nil ? 5 : 0) - inset) / 2)
    }
}

public enum LoomEndlessProgress {
    private static let easing = LoomTimingCurve(.named("easeInOut"))

    public static let turn = 1.5
    public static let angle = Float.pi + 0.58
    public static let grow = 1.25
    public static let shrink = 1.25
    public static let cycle = grow + shrink

    public static func rotation(at time: Double) -> Double { Double(angle) + phase(time, turn) * 2 * .pi }

    public static func stroke(at time: Double) -> (start: Double, end: Double) {
        let eased = easing.value(at: phase(time, cycle)) * cycle
        return (max(0, (eased - grow) / shrink), min(1, eased / grow))
    }

    private static func phase(_ time: Double, _ length: Double) -> Double { time / length - (time / length).rounded(.down) }
}
