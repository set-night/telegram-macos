@testable import LoomAudio
import LoomSIMD
import LoomUI
import XCTest

final class AudioStreamingTests: XCTestCase {
    private final class Player {
        private(set) var played = 0
        private(set) var heard: [Float?] = []
        private var queue: [(slot: Int, start: Int, samples: [Float])] = []

        func schedule(_ slot: Int, _ samples: [Float]) {
            let start = max(played, queue.last.map { $0.start + $0.samples.count } ?? 0)
            queue.append((slot, start, samples))
        }

        func play(_ frames: Int) {
            for frame in played..<played + frames {
                let sound = queue.first { $0.start <= frame && frame < $0.start + $0.samples.count }
                heard.append(sound.map { $0.samples[frame - $0.start] })
            }
            played += frames
            queue.removeAll { $0.start + $0.samples.count <= played }
        }

        func isPlaying(_ slot: Int) -> Bool { queue.contains { $0.slot == slot } }
    }

    private func clip(_ frames: Int, channels: Int = 1, rate: Int = 48000) -> LoomAudioClip {
        LoomAudioClip(name: "count", samples: (0..<frames * channels).map(Float.init), channels: channels, sourceRate: rate)
    }

    private func frames(_ cursor: inout LoomAudioCursor, _ count: Int) -> [Int] {
        var out: [Int] = []
        while out.count < count, let part = cursor.next(count - out.count) { out += Array(part) }
        return out
    }

    func testAClipIsReadOnceOrInALoop() {
        for _ in 0..<300 {
            let length = Int.random(in: 1...50), start = Int.random(in: 0...length), sound = clip(length)
            var once = LoomAudioCursor(sound, loop: false, from: Double(start) / 48000 + 1e-9)
            var loop = LoomAudioCursor(sound, loop: true, from: Double(start) / 48000 + 1e-9)
            var first: [Int] = [], again: [Int] = []
            for _ in 0..<12 {
                let count = Int.random(in: 1...60)
                first += frames(&once, count)
                again += frames(&loop, count)
            }
            XCTAssertEqual(first, Array(Array(start..<length).prefix(first.count)))
            XCTAssertEqual(again, again.indices.map { (start + $0) % length })
            XCTAssertGreaterThanOrEqual(again.count, 12)
        }
    }

    func testAStartOutsideTheClipIsMovedInside() {
        let sound = clip(100, channels: 2, rate: 100)
        var before = LoomAudioCursor(sound, loop: false, from: -3), after = LoomAudioCursor(sound, loop: false, from: 5)
        XCTAssertEqual(before.next(10), 0..<10)
        XCTAssertNil(after.next(10))
        var wrapped = LoomAudioCursor(sound, loop: true, from: 5), middle = LoomAudioCursor(sound, loop: false, from: 0.905)
        XCTAssertEqual(wrapped.next(10), 0..<10)
        XCTAssertEqual(middle.next(50), 90..<100)
        XCTAssertNil(middle.next(50))
        var empty = LoomAudioCursor(clip(0), loop: true, from: 0)
        XCTAssertNil(empty.next(10))
    }

    func testTheStreamAndTheNodeShareAPitch() {
        for step in 0...150 {
            let pitch = 0.25 + Float(step) / 40
            var rate = LoomAudioRate()
            rate.change(to: pitch)
            rate.start(loop: false)
            XCTAssertEqual(rate.heard, pitch, accuracy: 1e-6)
            XCTAssertTrue(LoomAudioRate.nodeLimits.contains(rate.node), "\(pitch)")
            XCTAssertEqual(rate.stream, pitch < 0.5 ? 0.5 : pitch > 2 ? 2 : 1, "the stream only helps outside the limits of the node: \(pitch)")
        }
    }

    func testALoopKeepsThePitchOfTheNodeAlone() {
        var rate = LoomAudioRate()
        rate.change(to: 3)
        rate.start(loop: true)
        XCTAssertEqual([rate.stream, rate.node, rate.heard], [1, 2, 2])
        for (pitch, heard) in [(0.8, 0.8), (1.6, 1.6), (4, 2), (0.25, 0.5)] as [(Float, Float)] {
            rate.change(to: pitch)
            XCTAssertEqual(rate.heard, heard)
        }
        rate.change(to: 3)
        rate.start(loop: false)
        XCTAssertEqual(rate.heard, 3)
        rate.change(to: 0.8)
        XCTAssertEqual(rate.heard, 1, "a sound that has started keeps its share of the stream")
        rate.start(loop: false)
        XCTAssertEqual([rate.stream, rate.heard], [1, 0.8])
    }

    func testASoundEndsWhenItsPlayerIsThrough() {
        final class Limited: LoomAudioPlayer {
            private var tempo = LoomAudioRate()
            var volume: Float = 1, pan: Float = 0, position = SIMD3<Float>.zero, usesHRTF = false
            var rate: Float {
                get { tempo.heard }
                set { tempo.change(to: newValue) }
            }
            let isPlaying = true, isAttached = true, bufferBytes = 0
            func load(_ clip: LoomAudioClip, loop: Bool, from offset: Double) { tempo.start(loop: loop) }
            func play() {}
            func pause() {}
            func stop() {}
            func service() {}
        }
        final class Driver: LoomAudioDriver, LoomAudioGraph {
            let failed = false, isRunning = true
            var reconfigured: (() -> Void)?, resumed: (() -> Void)?
            func makeGraph() -> LoomAudioGraph { self }
            func start() -> Bool { true }
            func pause() {}
            func stop() {}
            func isRendering() -> Bool { true }
            func renderOffline(_ frames: Int) -> Int? { frames }
            func attach() {}
            func detach() {}
            func setVolumes(master: Float, effects: Float, music: Float) {}
            func setDistance(_ distance: LoomAudioDistance) {}
            func setListener(_ listener: LoomAudioListener) {}
            func makePlayer(_ kind: LoomAudioVoiceKind) -> LoomAudioPlayer { Limited() }
        }
        let engine = LoomAudioEngine(offline: true, driver: Driver())
        let session = LoomAudioSession(engine: engine)
        defer { session.close() }
        for (start, change, end) in [(1.5, 4, 0.5), (1.5, 1, 1), (3, 4, 0.25), (3, 0.5, 1), (0.25, 1, 1), (0.5, 0.25, 2)] as [(Float, Float, Double)] {
            session.play(clip(48000), key: "shot", pitch: start, pitched: true)
            XCTAssertEqual(session.voices[0].ends - engine.now, 1 / Double(start) + 0.05, accuracy: 1e-6)
            session.set(key: "shot", volume: nil, pitch: change)
            XCTAssertEqual(session.voices[0].ends - engine.now, end + 0.05, accuracy: 1e-6, "from \(start) to \(change)")
            session.stopAll(fade: 0)
        }
    }

    func testAStreamHasNoGapsAndNeverRefillsABufferThatStillPlays() {
        for round in 0..<200 {
            let loop = round % 2 == 0, length = Int.random(in: 1...900), chunk = Int.random(in: 20...80), slots = Int.random(in: 2...4)
            let player = Player()
            var ring = LoomAudioRing(), cursor = LoomAudioCursor(clip(length), loop: loop, from: 0)
            func schedule(_ slot: Int) {
                XCTAssertFalse(player.isPlaying(slot))
                var samples: [Float] = []
                guard ring.refill(slot, {
                    samples = frames(&cursor, chunk).map(Float.init)
                    return (samples.count, samples.count < chunk)
                }) else { return }
                player.schedule(slot, samples)
            }
            ring.start(slots: slots)
            for slot in 0..<slots { schedule(slot) }
            for _ in 0..<40 {
                player.play(Int.random(in: 1...chunk * (slots - 1)))
                while let slot = ring.takeFinished(at: player.played) { schedule(slot) }
            }
            let expected = player.heard.indices.map { loop || $0 < length ? Float($0 % length) : nil }
            XCTAssertEqual(player.heard, expected, "length \(length) chunk \(chunk) slots \(slots) loop \(loop)")
            XCTAssertTrue(ring.isEnded || loop || player.played < length)
            XCTAssertFalse(ring.isEnded && loop)
        }
    }

    func testALateStreamGoesOnWhereItStopped() {
        let player = Player()
        var ring = LoomAudioRing(), cursor = LoomAudioCursor(clip(1000), loop: false, from: 0)
        func schedule(_ slot: Int) {
            let samples = frames(&cursor, 10).map(Float.init)
            if ring.refill(slot, { (samples.count, false) }) { player.schedule(slot, samples) }
        }
        ring.start(slots: 3)
        for slot in 0..<3 { schedule(slot) }
        player.play(45)
        while let slot = ring.takeFinished(at: player.played) { schedule(slot) }
        player.play(5)
        XCTAssertNil(ring.takeFinished(at: player.played), "the first late buffer plays until 55")
        player.play(20)
        XCTAssertEqual(ring.takeFinished(at: player.played), 0)
        XCTAssertEqual(ring.takeFinished(at: player.played), 1)
        XCTAssertNil(ring.takeFinished(at: player.played))
        player.play(5)
        XCTAssertEqual(ring.takeFinished(at: player.played), 2, "a buffer is free as soon as its last frame has played")
        XCTAssertEqual(player.heard.compactMap { $0 }, (0..<60).map(Float.init))
        XCTAssertEqual(player.heard[30..<45].compactMap { $0 }, [])
    }

    func testBuffersOfAnEarlierSoundAreNotRefilled() {
        var ring = LoomAudioRing()
        XCTAssertFalse(ring.refill(0) { (1, false) }, "nothing has started")
        ring.expireTickets()
        ring.start(slots: 2)
        let first = ring.ticket
        XCTAssertTrue(ring.accepts(first))
        XCTAssertTrue(ring.refill(0) { (500, false) })
        ring.expireTickets()
        ring.start(slots: 2)
        XCTAssertTrue(ring.refill(0) { (5, false) })
        XCTAssertEqual(ring.takeFinished(at: 5), 0, "a new sound starts at zero")
        XCTAssertFalse(ring.accepts(first))
        XCTAssertTrue(ring.accepts(ring.ticket))
        XCTAssertTrue(ring.refill(0) { (5, true) }, "the last part still plays")
        XCTAssertFalse(ring.accepts(ring.ticket))
        XCTAssertFalse(ring.refill(1) { (5, false) })
        XCTAssertNil(ring.takeFinished(at: 100))
        ring.start(slots: 2)
        XCTAssertFalse(ring.refill(0) { (0, false) })
        XCTAssertTrue(ring.isEnded, "nothing to play ends the stream")
    }

    func testInputsHandOutTheHighestBusOfEachBlockFirst() {
        var inputs = LoomAudioInputs(count: 2)
        XCTAssertEqual([inputs.takeHighest(), inputs.takeHighest()], [1, 0])
        XCTAssertTrue(inputs.isFull)
        XCTAssertEqual([inputs.takeHighest(), inputs.takeHighest()], [3, 2])
        inputs.giveBack(1)
        XCTAssertFalse(inputs.isFull)
        XCTAssertEqual(inputs.takeHighest(), 1)
        XCTAssertEqual((0..<4).map { _ in inputs.takeHighest() }, [7, 6, 5, 4])
    }

    func testOutputIsRenderingOnceItMovesOnAndUntilItStalls() {
        var watch = LoomAudioRenderWatch(), now: UInt64 = 1000
        let age = { (rendered: UInt64) in Double(now - rendered) / 1000 }
        watch.started(after: 900)
        XCTAssertFalse(watch.isRendering(last: nil, age: age))
        XCTAssertFalse(watch.isRendering(last: 900, age: age), "the time of the run before")
        XCTAssertTrue(watch.isRendering(last: 1000, age: age))
        now = 1249
        XCTAssertTrue(watch.isRendering(last: 1000, age: age))
        now = 1250
        XCTAssertFalse(watch.isRendering(last: 1000, age: age))
        XCTAssertTrue(watch.isRendering(last: 1200, age: age))
        now = 910
        XCTAssertTrue(watch.isRendering(last: 900, age: age), "the old time counts only until the output has moved on")
        watch.started(after: nil)
        XCTAssertTrue(watch.isRendering(last: 900, age: age))
    }

    func testDistanceMakesASoundQuieterUpToItsRange() {
        let near = LoomAudioDistance()
        for (distance, part) in [(0, 1), (0.5, 1), (1, 1), (2, 2), (4, 4), (60, 60), (500, 60)] as [(Float, Float)] {
            XCTAssertEqual(near.gain(at: distance), 1 / part, accuracy: 1e-6, "\(distance)")
        }
        let steep = LoomAudioDistance(range: 5, rolloff: 2)
        for (distance, part) in [(1, 1), (2, 3), (5, 9), (9, 9)] as [(Float, Float)] {
            XCTAssertEqual(steep.gain(at: distance), 1 / part, accuracy: 1e-6, "\(distance)")
        }
        XCTAssertEqual(LoomAudioDistance(range: 0.5).gain(at: 40), 1)
        XCTAssertEqual(LoomAudioDistance(range: -1, rolloff: -3), LoomAudioDistance(range: 60, rolloff: 0))
        XCTAssertEqual(LoomAudioDistance(rolloff: 0).gain(at: 40), 1)
        XCTAssertEqual(LoomAudioDistance(rolloff: .nan).rolloff, 0)
    }
}
