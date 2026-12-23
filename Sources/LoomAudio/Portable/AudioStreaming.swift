import Foundation

struct LoomAudioCursor {
    let clip: LoomAudioClip
    private let loop: Bool
    private var frame: Int

    init(_ clip: LoomAudioClip, loop: Bool, from offset: Double) {
        self.clip = clip
        self.loop = loop
        frame = max(0, Int(offset * Double(clip.sourceRate)))
    }

    mutating func next(_ count: Int) -> Range<Int>? {
        if frame >= clip.sourceFrames {
            guard loop, clip.sourceFrames > 0 else { return nil }
            frame = 0
        }
        let part = frame..<min(clip.sourceFrames, frame + count)
        frame = part.upperBound
        return part
    }
}

struct LoomAudioRate {
    static let nodeLimits: ClosedRange<Float> = 0.5...2
    private var wanted: Float = 1
    private(set) var stream: Float = 1

    var node: Float { clamp(wanted / stream, Self.nodeLimits.lowerBound, Self.nodeLimits.upperBound) }
    var heard: Float { stream * node }

    mutating func change(to rate: Float) { wanted = rate }

    mutating func start(loop: Bool) {
        stream = 1
        if !loop, !Self.nodeLimits.contains(wanted) { stream = wanted > 1 ? Self.nodeLimits.upperBound : Self.nodeLimits.lowerBound }
    }
}

struct LoomAudioRing {
    private(set) var isEnded = true
    private(set) var ticket = 0
    private var ends: [Int?] = []
    private var scheduled = 0

    mutating func start(slots: Int) {
        isEnded = false
        ends = [Int?](repeating: nil, count: slots)
        scheduled = 0
    }

    mutating func expireTickets() { ticket += 1 }

    mutating func end() { isEnded = true }

    func accepts(_ ticket: Int) -> Bool { ticket == self.ticket && !isEnded }

    mutating func refill(_ slot: Int, _ fill: () -> (frames: Int, isLast: Bool)) -> Bool {
        guard !isEnded else { return false }
        let filled = fill()
        isEnded = filled.isLast || filled.frames == 0
        guard filled.frames > 0 else { return false }
        scheduled += filled.frames
        ends[slot] = scheduled
        return true
    }

    mutating func takeFinished(at played: Int) -> Int? {
        guard !isEnded, let slot = ends.firstIndex(where: { $0.map { $0 <= played } ?? false }) else { return nil }
        ends[slot] = nil
        scheduled = max(scheduled, played)
        return slot
    }
}

struct LoomAudioInputs {
    private var free: [Int]
    private var count: Int

    init(count: Int) {
        free = Array(0..<count)
        self.count = count
    }

    var isFull: Bool { free.isEmpty }

    mutating func takeHighest() -> Int {
        if free.isEmpty {
            free = Array(count..<count * 2)
            count *= 2
        }
        return free.removeLast()
    }

    mutating func giveBack(_ bus: Int) {
        free.append(bus)
    }
}

struct LoomAudioRenderWatch {
    static let stallSeconds = 0.25
    private var baseline: UInt64?

    mutating func started(after rendered: UInt64?) { baseline = rendered }

    mutating func isRendering(last rendered: UInt64?, age: (UInt64) -> Double) -> Bool {
        guard let rendered, rendered != baseline else { return false }
        baseline = nil
        return age(rendered) < Self.stallSeconds
    }
}
