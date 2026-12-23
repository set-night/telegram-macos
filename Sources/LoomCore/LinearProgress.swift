import Foundation

public struct LoomLinearOptions: Equatable {
    public enum Align { case bottom, center, top }

    public var align: Align = .bottom
    public var round = false
    public var radius: CGFloat?
    public var minimum = false
    public var fetching: CGFloat = 0
    public var fetchingColor: Value = .null
    public var ranges: [Range<CGFloat>] = []
    public var preview: CGFloat?
    public var previewColor: Value = .null
    public var scrubber = ""
    public var live = true
    public var scrubUsesControlWidth = false

    public struct Playback: Equatable {
        public var duration: Double
        public var begin: Double?
        public var offset: Double
        public var speed: Float
        public var seek: Int?

        public init(duration: Double, begin: Double? = nil, offset: Double = 0, speed: Float = 1, seek: Int? = nil) {
            self.duration = duration
            self.begin = begin
            self.offset = offset
            self.speed = speed
            self.seek = seek
        }
    }

    public init(_ v: Value) {
        guard case let .record(r) = v else { return }
        for (k, value) in r {
            switch k {
            case "align":
                switch value.text {
                case "center": align = .center
                case "top": align = .top
                default: align = .bottom
                }
            case "round": round = value.isTruthy
            case "radius": radius = value.asDouble.map { CGFloat($0) }
            case "minimum": minimum = value.isTruthy
            case "fetching": fetching = value.asDouble.map { CGFloat($0) } ?? 0
            case "fetchingColor": fetchingColor = value
            case "preview": preview = value.asDouble.map { CGFloat($0) }
            case "previewColor": previewColor = value
            case "scrubber": scrubber = value.text
            case "live": live = value.isTruthy
            case "scrubUsesControlWidth": scrubUsesControlWidth = value.isTruthy
            case "ranges":
                ranges = (value.asList ?? []).compactMap { item in
                    guard let pair = item.asList, pair.count == 2, let a = pair[0].asDouble, let b = pair[1].asDouble, a <= b else { return nil }
                    return CGFloat(a)..<CGFloat(b)
                }
            default: break
            }
        }
    }

    private static let durationField = LoomFieldSite.make("duration")
    private static let beginField = LoomFieldSite.make("begin")
    private static let offsetField = LoomFieldSite.make("offset")
    private static let speedField = LoomFieldSite.make("speed")
    private static let seekField = LoomFieldSite.make("seek")

    public static func playback(_ v: Value) -> Playback? {
        guard case let .record(p) = v, let duration = durationField.read(p).asDouble else { return nil }
        return Playback(duration: duration, begin: beginField.read(p).asDouble, offset: offsetField.read(p).asDouble ?? 0, speed: Float(speedField.read(p).asDouble ?? 1), seek: seekField.read(p).asDouble.flatMap { Int(exactly: $0.rounded(.towardZero)) })
    }
    public func keepsLayout(from a: CGFloat, to b: CGFloat) -> Bool {
        for r in ranges where r.contains(a) != r.contains(b) { return false }
        return preview == nil || showsPreview(over: a) == showsPreview(over: b)
    }

    private var previewFraction: CGFloat { LoomLinearGeometry.unit(preview ?? 0) }

    private func showsPreview(over value: CGFloat) -> Bool { preview != nil && previewFraction > LoomLinearGeometry.unit(value) }

    fileprivate func previewWidth(over value: CGFloat, in width: CGFloat) -> CGFloat? { showsPreview(over: value) ? width * previewFraction : nil }

    public func container(in bounds: CGRect, height: CGFloat, insets: Insets, scale: CGFloat) -> CGRect {
        let w = bounds.width - insets.leading - insets.trailing
        switch align {
        case .bottom: return CGRect(x: insets.leading, y: bounds.height - height, width: w, height: height)
        case .top: return CGRect(x: insets.leading, y: 0, width: w, height: height)
        case .center: return CGRect(x: insets.leading, y: LoomLinearGeometry.floor((bounds.height - height) / 2, scale), width: w, height: height)
        }
    }

    public func scrubFraction(atX x: CGFloat, bounds: CGRect, container: CGRect) -> Double {
        guard scrubUsesControlWidth else { return Double(Float(LoomLinearGeometry.fraction(atX: x, in: container))) }
        guard bounds.width > 0 else { return 0 }
        return Double(min(max((x - bounds.minX) / bounds.width, 0), 1))
    }
}

public struct LoomLinearGeometry: Equatable {
    public let container: CGRect
    public let radius: CGFloat
    public let trackRadius: CGFloat
    public let progressRadius: CGFloat
    public let progress: CGRect
    public let fetching: CGRect
    public let ranges: [CGRect]
    public let preview: CGRect?
    private let height: CGFloat
    private let scale: CGFloat

    public init(_ options: LoomLinearOptions, value: CGFloat, height: CGFloat, insets: Insets, bounds: CGRect, scale: CGFloat) {
        let c = options.container(in: bounds, height: height, insets: insets, scale: scale)
        container = c
        radius = options.round ? c.height / 2 : 0
        trackRadius = options.round ? height / 2 : 0
        progressRadius = options.radius ?? trackRadius
        progress = CGRect(x: 0, y: 0, width: Self.floor(max(c.width * value, options.minimum ? height : 0), scale), height: height)
        fetching = CGRect(x: 0, y: 0, width: max(0, Self.floor(c.width * options.fetching, scale)), height: max(0, height))
        ranges = options.ranges.isEmpty ? [] : options.ranges.filter { $0.contains(value) }.map {
            CGRect(x: $0.lowerBound * c.width, y: Self.floor((c.height - height) / 2, scale), width: ($0.upperBound - $0.lowerBound) * c.width, height: height)
        }
        preview = options.previewWidth(over: value, in: c.width).map { CGRect(x: 0, y: 0, width: Self.floor($0, scale), height: height) }
        self.height = height
        self.scale = scale
    }

    public static func floor(_ v: CGFloat, _ scale: CGFloat) -> CGFloat {
        let s = max(1, scale)
        return (v * s).rounded(.down) / s
    }

    public static func value(_ value: Double, from low: Double, to high: Double) -> CGFloat {
        let span = high - low, fraction = CGFloat(span > 0 ? max(0, min(1, (value - low) / span)) : 0)
        return fraction.isNaN ? 1 : fraction
    }

    fileprivate static func unit(_ v: CGFloat) -> CGFloat { min(max(v.isNaN ? 0 : v, 0), 1) }

    public static func fraction(atX x: CGFloat, in container: CGRect) -> CGFloat {
        guard container.width > 0 else { return 0 }
        return min(max(max(x - container.minX, 0) / container.width, 0), 1)
    }

    public func progress(playedTo position: Double) -> CGRect {
        CGRect(x: 0, y: 0, width: Self.floor(container.width * CGFloat(position), scale), height: height)
    }

    private func scrubberY(_ size: CGSize, in bounds: CGRect) -> CGFloat { Self.floor((bounds.height - size.height) / 2, scale) }

    public func scrubber(_ size: CGSize, in bounds: CGRect) -> CGRect {
        let x = max(0, min(container.minX + progress.width - size.width / 2, container.maxX - size.width))
        return CGRect(origin: CGPoint(x: x, y: scrubberY(size, in: bounds)), size: size)
    }

    public func scrubber(_ size: CGSize, in bounds: CGRect, playedTo position: Double) -> CGRect {
        let x = container.minX + container.width * CGFloat(position) - size.width / 2
        return CGRect(origin: CGPoint(x: x, y: scrubberY(size, in: bounds)), size: size)
    }
}

public struct LoomLinearPlayer {
    public enum Step: Equatable {
        case keep, stop
        case start(LoomLinearOptions.Playback)
    }

    private struct Run {
        let seek: Int?
        let duration: Double
        let begin: Double
        let offset: Double
        let speed: Float
        let width: CGFloat
        let scrubber: CGRect

        var end: Double { begin + (duration - offset) / Double(speed) }

        func time(at t: Double) -> Double { (t - begin) * Double(speed) + offset }

        func continues(_ b: Run) -> Bool {
            seek == b.seek && speed == b.speed && duration == b.duration && width == b.width && scrubber == b.scrubber
                && abs((offset - b.offset) + (b.begin - begin) * Double(speed)) < 0.2
        }
    }

    public private(set) var source: LoomLinearOptions.Playback?
    private var run: Run?

    public init() {}

    public var isPlaying: Bool { run != nil }

    public func isRunning(at t: Double) -> Bool { run.map { $0.speed <= 0 || t < $0.end } ?? false }

    public mutating func apply(_ p: LoomLinearOptions.Playback, at t: Double, attached: Bool, width: CGFloat, scrubber: CGRect = .zero) -> Step {
        if source == p, attached { return .keep }
        var start = p
        if p.begin == nil, source == p, let run {
            start.begin = run.begin
            start.offset = run.offset
        }
        source = p
        let next = Run(seek: p.seek, duration: p.duration, begin: start.begin ?? t, offset: start.offset, speed: p.speed, width: width, scrubber: scrubber)
        if let run, attached, run.continues(next) { return .keep }
        if next.speed > 0, t >= next.end {
            run = nil
            return .stop
        }
        run = next
        return .start(start)
    }

    public func position(at t: Double) -> Double {
        guard let run, run.duration > 0 else { return 1 }
        let fraction = run.time(at: t) / run.duration
        return fraction.isNaN ? 0 : max(0, min(1, fraction))
    }

    public func wait(at t: Double, steps: Double) -> Double? {
        guard let run, run.duration > 0, run.speed != 0, steps > 0 else { return nil }
        let time = run.time(at: t), forward = run.speed > 0, speed = abs(Double(run.speed))
        let left = forward ? run.duration - time : time
        let early = forward ? -time : time - run.duration
        guard left > 0 else { return nil }
        let wait = (early > 0 ? early : min(left, run.duration / steps)) / speed
        return wait.isFinite ? wait : nil
    }
}
