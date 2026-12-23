import LoomGeometry

public struct WaveformMetrics: Equatable {
    public var bar: CGFloat = 2
    public var gap: CGFloat = 1
    public var minHeight: CGFloat = 2
    public var maxHeight: CGFloat = 11
    public var radius: CGFloat = 1
    public var alignsToBottom = false

    public init() {}

    public init(_ v: Value) {
        guard case let .record(r) = v else { return }
        if let x = r["width"]?.asDouble { bar = max(0.5, CGFloat(x)) }
        if let x = r["gap"]?.asDouble { gap = max(0, CGFloat(x)) }
        if let x = r["min"]?.asDouble { minHeight = max(0, CGFloat(x)) }
        if let x = r["max"]?.asDouble { maxHeight = max(0, CGFloat(x)) }
        if let x = r["radius"]?.asDouble { radius = max(0, CGFloat(x)) }
        alignsToBottom = r["alignment"]?.asString == "bottom"
    }
}

public enum WaveformProgress {
    public static func trim(min lower: Double, max upper: Double) -> Range<CGFloat> {
        guard !lower.isNaN else { return trim(min: 0, max: upper) }
        let from = CGFloat(lower)
        if upper > lower { return from ..< CGFloat(upper) }
        return lower == 0 && upper == 0 ? 0 ..< .greatestFiniteMagnitude : from ..< from
    }

    public static func peaks<Source: Collection>(_ source: Source, most: Int = .max) -> [CGFloat] where Source.Element == Value {
        source.prefix(most).map { CGFloat(max(0, min(1, $0.asDouble ?? 0))) }
    }

    public static func playedWidth(progress: CGFloat, trim: Range<CGFloat>) -> CGFloat {
        max(0, min(progress, trim.upperBound) - trim.lowerBound)
    }
}

public struct WaveformBar: Equatable {
    public let rect: CGRect
    public let radius: CGFloat
    public let inside: Bool
}

public enum WaveformBars {
    public static func most(_ m: WaveformMetrics, width: CGFloat) -> Int {
        let step = m.bar + m.gap
        return step > 0 && width > 0 ? max(0, Int(exactly: floor((width + m.gap) / step)) ?? 0) : 0
    }

    public static func layout<Source: Collection>(_ source: Source, metrics m: WaveformMetrics, height: CGFloat, width: CGFloat, trim: Range<CGFloat>) -> [WaveformBar] where Source.Element == Value {
        layout(peaks: WaveformProgress.peaks(source, most: most(m, width: width)), metrics: m, height: height, width: width, trim: trim)
    }

    public static func layout(peaks: [CGFloat], metrics m: WaveformMetrics, height: CGFloat, width: CGFloat, trim: Range<CGFloat>) -> [WaveformBar] {
        let step = m.bar + m.gap
        return (0 ..< min(peaks.count, most(m, width: width))).map { i in
            let x = CGFloat(i) * step
            let h = min(m.maxHeight, max(m.minHeight, peaks[i] * m.maxHeight))
            let radius = min(m.radius, m.bar / 2, h / 2)
            let y = m.alignsToBottom ? height - h : (height - h) / 2
            let rect = CGRect(x: x, y: y, width: m.bar, height: h)
            return WaveformBar(rect: rect, radius: radius, inside: trim.contains(x + m.bar / 2))
        }
    }
}
