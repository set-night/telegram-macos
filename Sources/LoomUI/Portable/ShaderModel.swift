import LoomCore
import LoomGeometry

struct LoomShaderTween<Value> {
    private(set) var start: Value?
    private var curve: LoomCurve?
    private var elapsed = 0.0

    var progress: (start: Value, amount: Float)? {
        guard let start, let curve else { return nil }
        return (start, Float(curve.progress(at: elapsed)))
    }

    var isMoving: Bool { curve != nil }

    mutating func begin(from start: Value, curve: LoomCurve) {
        self.start = start
        self.curve = curve
        elapsed = 0
    }

    mutating func stop() {
        start = nil
        curve = nil
    }

    mutating func step(_ dt: Double) {
        guard let curve else { return }
        elapsed += dt
        if elapsed >= curve.duration + curve.delay { stop() }
    }
}

struct LoomShaderPlayback {
    private let start: Double
    private var pausedAt: Double?
    private var skipped = 0.0

    init(start: Double) { self.start = start }

    func time(at now: Double) -> Double { (pausedAt ?? now - start) - skipped }

    mutating func pause(at now: Double) {
        if pausedAt == nil { pausedAt = now - start }
    }

    mutating func resume(at now: Double) {
        guard let paused = pausedAt else { return }
        skipped += now - start - paused
        pausedAt = nil
    }
}

struct LoomShaderWatchdog {
    static let strikes = 3

    var budget = 0.008
    private var strikes = 0

    static func budget(trusted: Bool) -> Double { trusted ? 0.008 : 0.002 }

    mutating func trips(after seconds: Double) -> Bool {
        guard seconds > 0 else { return false }
        strikes = seconds > budget ? strikes + 1 : 0
        return strikes >= Self.strikes
    }
}

struct LoomShaderModel {
    enum Step {
        case wait, draw, capture
    }

    enum Output {
        case still, live, once
    }

    static let largestCapture = 8192

    private(set) var name = ""
    private(set) var arguments = [Float](repeating: 0, count: LoomShaderUniforms.floats)
    private(set) var fill = false
    private(set) var still = false
    private(set) var animated = false
    private(set) var needsDraw = true
    private(set) var needsCapture = false
    private(set) var isDynamic = false
    private(set) var draws = 0
    private var tween = LoomShaderTween<[Float]>()
    private var signature: Int?
    private var drawnSize = CGSize.zero
    private var framesInFlight = 0

    var isMoving: Bool { tween.isMoving }

    var shownArguments: [Float] {
        guard let (start, amount) = tween.progress else { return arguments }
        return zip(start, arguments).map { $0 + ($1 - $0) * amount }
    }

    func curve(_ curve: LoomCurve?) -> LoomCurve? { draws > 0 ? curve : nil }

    mutating func apply(_ request: LoomShaderRequest, arguments: [Float], curve: LoomCurve?) -> (moves: Bool, startsOrStops: Bool) {
        let look = request.name == name && request.fill == fill
        var moves = false
        if !look || arguments != self.arguments {
            if look, request.tweensArguments, let curve = self.curve(curve) {
                tween.begin(from: shownArguments, curve: curve)
                moves = true
            } else {
                tween.stop()
            }
            if request.fill != fill { signature = nil }
            name = request.name
            fill = request.fill
            self.arguments = arguments
            change()
        }
        if request.still != still {
            still = request.still
            needsDraw = true
        }
        defer { animated = request.animated }
        return (moves, request.animated != animated)
    }

    mutating func point(_ value: SIMD4<Float>, slot: Int, passesChanged: Bool) -> Bool {
        guard passesChanged || LoomShaderUniforms.value(slot: slot, of: arguments) != value else { return false }
        LoomShaderUniforms.set(value, slot: slot, in: &arguments)
        invalidate()
        return true
    }

    mutating func change() {
        if draws > 0 { isDynamic = true }
        needsDraw = true
    }

    mutating func invalidate() {
        isDynamic = true
        needsDraw = true
    }

    mutating func redraw() { needsDraw = true }

    mutating func step(_ dt: Double) {
        tween.step(dt)
        needsDraw = true
    }

    static func canCapture(width: Int, height: Int) -> Bool { max(width, height) <= largestCapture }

    mutating func refresh(size: CGSize, hasTexture: Bool, isTooLarge: Bool, signature: () -> Int) -> Step {
        if fill {
            if size != drawnSize { needsDraw = true }
        } else {
            let lacksTexture = needsDraw && !hasTexture
            if signature() != self.signature || lacksTexture && !isTooLarge {
                needsCapture = true
                return .capture
            }
            if lacksTexture { return .wait }
        }
        return needsDraw ? .draw : .wait
    }

    mutating func requestCapture(width: Int, height: Int) -> Bool {
        guard Self.canCapture(width: width, height: height) else { return false }
        needsCapture = true
        return true
    }

    mutating func captured(_ signature: Int) {
        needsCapture = false
        self.signature = signature
    }

    func output(isManual: Bool) -> Output {
        if animated && !isManual { return .live }
        return still ? .still : .once
    }

    mutating func beginLiveFrame() -> Bool {
        guard framesInFlight == 0 else {
            needsDraw = true
            return false
        }
        framesInFlight += 1
        return true
    }

    mutating func endLiveFrame() { framesInFlight -= 1 }

    mutating func drew(size: CGSize) {
        drawnSize = size
        needsDraw = false
        draws += 1
    }

    var keepsTexture: Bool { animated || isDynamic || fill }
}
