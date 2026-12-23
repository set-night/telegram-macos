import Foundation

public struct LoomProgressRing: Equatable {
    public let size: CGSize
    public let lineWidth: CGFloat
    public let radius: CGFloat

    public init(size: CGSize, lineWidth wanted: CGFloat?, inset: CGFloat) {
        self.size = size
        lineWidth = wanted ?? max(1.6, 2.25 * (size.width / 50))
        radius = max(0, (size.width - lineWidth - (wanted == nil ? 5 : 0) - inset) / 2)
    }
}

public struct LoomProgressFill: Equatable {
    private static let easing = LoomTimingCurve(.named("easeInOut"))

    public let from: CGFloat
    public let to: CGFloat
    public let begin: Double

    public init(from: CGFloat, to: CGFloat, begin: Double) {
        self.from = from
        self.to = to
        self.begin = begin
    }

    public var duration: Double {
        let delta = max(0, to - from)
        return 0.2 + (delta > 0.25 ? Double(min(0.45, 0.45 * ((delta - 0.25) * 5))) : 0)
    }

    public func end(at time: Double) -> CGFloat { from + (to - from) * CGFloat(Self.easing.value(at: (time - begin) / duration)) }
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
