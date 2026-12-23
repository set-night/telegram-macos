import LoomCore
import LoomGeometry

public struct LoomRowMotionPlan {
    public var slides = false
    public var resizes = false
    public var fadeIn: Set<AnyHashable> = []
    public var fadeOut: Set<AnyHashable> = []
    public var enterOffset: [AnyHashable: CGFloat] = [:]
    public var follows = false
    public var anchor: AnyHashable?
    public var clips: Set<AnyHashable> = []

    public init(slides: Bool = false, resizes: Bool = false, fadeIn: Set<AnyHashable> = [], fadeOut: Set<AnyHashable> = [], enterOffset: [AnyHashable: CGFloat] = [:], follows: Bool = false, anchor: AnyHashable? = nil, clips: Set<AnyHashable> = []) {
        self.slides = slides
        self.resizes = resizes
        self.fadeIn = fadeIn
        self.fadeOut = fadeOut
        self.enterOffset = enterOffset
        self.follows = follows
        self.anchor = anchor
        self.clips = clips
    }

    public mutating func merge(_ other: LoomRowMotionPlan) {
        slides = slides || other.slides
        follows = follows || other.follows
        anchor = anchor ?? other.anchor
        resizes = resizes || other.resizes
        fadeIn.formUnion(other.fadeIn)
        fadeOut.formUnion(other.fadeOut)
        enterOffset.merge(other.enterOffset) { _, new in new }
        clips.formUnion(other.clips)
    }

    public var isEmpty: Bool {
        !slides && !resizes && fadeIn.isEmpty && fadeOut.isEmpty && enterOffset.isEmpty
    }
}

struct LoomRowMotionRules {
    struct Entry: Equatable {
        let start: CGRect?
        let entering: Bool
        let fades: Bool
    }

    let duration: Double
    let curve: String
    let resizeTolerance: CGFloat
    let entryDirectives: [Int]
    let clippingDirectives: [Bool]

    init(document: Document?) {
        duration = document?.meta["duration"]?.asDouble ?? 0.2
        curve = document?.meta["curve"]?.asString ?? "easeOut"
        resizeTolerance = CGFloat(document?.meta["resizeTolerance"]?.asDouble ?? 0.5)
        let entry = document?.state.first { $0.name == "entryDirectives" }?.initial.asList?.compactMap(\.asInt) ?? []
        entryDirectives = entry.count == 128 ? entry : [Int](repeating: 0, count: 128)
        let clipping = document?.state.first { $0.name == "clippingDirectives" }?.initial.asList?.map(\.isTruthy) ?? []
        clippingDirectives = clipping.count == 32 ? clipping : [Bool](repeating: false, count: 32)
    }

    func entry(_ id: AnyHashable, in plan: LoomRowMotionPlan, from previous: CGRect?, to frame: CGRect, hosted: Bool, down: CGFloat) -> Entry {
        let offset = plan.enterOffset[id]
        let fadingIn = plan.fadeIn.contains(id)
        let facts = (plan.slides ? 1 : 0) | (plan.resizes ? 2 : 0) | (previous != nil ? 4 : 0) | (offset != nil ? 8 : 0) | (hosted ? 16 : 0)
            | (fadingIn ? 32 : 0) | (fadingIn && plan.fadeOut.contains(id) ? 64 : 0)
        let directive = entryDirectives[facts]
        let entering = directive & 2 != 0
        let start = directive & 1 != 0 ? previous : entering ? offset.map { frame.offsetBy(dx: 0, dy: $0 * down) } : nil
        return Entry(start: start, entering: entering, fades: directive & 4 != 0)
    }

    func reshapes(from old: CGRect, to new: CGRect) -> Bool {
        resizes(from: old.height, to: new.height) || abs(old.width - new.width) > resizeTolerance
    }

    func resizes(from old: CGFloat, to new: CGFloat) -> Bool { abs(old - new) > resizeTolerance }

    func clips(_ id: AnyHashable, in plan: LoomRowMotionPlan, wasClipping: Bool, hosted: Bool) -> Bool {
        clippingDirectives[3 | (hosted ? 4 : 0) | (wasClipping ? 8 : 0) | (plan.clips.contains(id) ? 16 : 0)]
    }

    static func clipArea(of row: CGRect, height: CGFloat, down: CGFloat) -> CGRect {
        let wide = row.insetBy(dx: -row.width, dy: 0)
        return CGRect(x: wide.minX, y: down > 0 ? row.minY : row.maxY - height, width: wide.width, height: height)
    }

    static func anchor(of frame: CGRect, centered: Bool) -> CGPoint {
        CGPoint(x: frame.midX, y: centered ? frame.midY : frame.minY)
    }

    static func isVisible(_ delta: CGPoint) -> Bool { abs(delta.x) > 0.25 || abs(delta.y) > 0.25 }

    static func innerShift(from old: CGFloat, carried: CGFloat) -> CGFloat? {
        abs(old - carried) > 0.5 ? old - carried : nil
    }

    static func moves(keyPath path: String) -> Bool {
        path.hasPrefix("position") || path.hasPrefix("transform") || path == "bounds" || path.hasPrefix("bounds.")
    }
}

struct LoomKeepMargin {
    struct Ticket {
        let generation: Int
        let keep: CGFloat
        let raised: CGFloat?
    }

    private var original: CGFloat?
    private var raised: CGFloat?
    private var generation = 0

    mutating func raise(_ keep: CGFloat, to height: CGFloat) -> Bool {
        guard keep < height else { return false }
        original = original ?? keep
        raised = height
        return true
    }

    mutating func release() -> Ticket? {
        guard let original else { return nil }
        generation &+= 1
        return Ticket(generation: generation, keep: original, raised: raised)
    }

    mutating func restore(_ ticket: Ticket, current: CGFloat?) -> CGFloat? {
        guard ticket.generation == generation else { return nil }
        original = nil
        raised = nil
        guard let current, ticket.raised == nil || current == ticket.raised else { return nil }
        return ticket.keep
    }
}

struct LoomInstalledGlide {
    let times: [Double]
    let positions: [CGFloat]
    let base: CGFloat
    let first: Double
    let span: Double

    init(times: [Double], values: [CGFloat], base: CGFloat) {
        self.times = times
        positions = values.map { $0 + base }
        self.base = base
        first = times.first ?? 0
        span = max((times.last ?? 0) - first, 1.0 / 240)
    }

    static func moves(_ values: [CGFloat], at times: [Double]) -> Bool { !times.isEmpty && values.contains { abs($0) > 0.01 } }

    var keyTimes: [Double] { times.map { ($0 - first) / span } }

    func matches(_ times: [Double], _ values: [CGFloat], base: CGFloat) -> Bool {
        guard times.count == self.times.count, values.count == positions.count else { return false }
        for index in times.indices where abs(times[index] - self.times[index]) > 0.000001 || abs(values[index] + base - positions[index]) > 0.001 {
            return false
        }
        return true
    }
}
