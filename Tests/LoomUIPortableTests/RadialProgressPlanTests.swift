@testable import LoomUI
import XCTest

final class RadialProgressPlanTests: XCTestCase {
    private func model(_ glyph: RadialGlyph, progress: CGFloat = 0) -> RadialProgressModel {
        var model = RadialProgressModel()
        model.set(RadialState(glyph: glyph, progress: progress, force: false), animated: false, at: 0, reduceMotion: false)
        return model
    }

    func testFramesCoverEveryMomentAnAnimationEnds() {
        var model = model(.remote)
        XCTAssertEqual(model.frames(from: 1, reduceMotion: false).map(\.time), [1])
        model.set(RadialState(glyph: .fetching, progress: 0.5, force: false), animated: true, at: 1, reduceMotion: false)
        let frames = model.frames(from: 1, reduceMotion: false)
        XCTAssertEqual(frames.map(\.time), [1, 1.3, 1.4, 1.7])
        XCTAssertEqual(frames.map(\.rotating), [false, false, true, true])
        XCTAssertEqual(frames.last?.progress ?? 0, 0.5, accuracy: 1e-9)
        XCTAssertEqual(model.frames(from: 1.35, reduceMotion: false).map(\.time), [1.35, 1.4, 1.7])
        XCTAssertEqual(model.frame(at: 1.4, reduceMotion: false).body, frames[2].body)
        XCTAssertNotNil(model.flowTrack)
        var straight = self.model(.remote)
        straight.clockwise = false
        straight.set(RadialState(glyph: .fetching, progress: 0.5, force: false), animated: true, at: 1, reduceMotion: false)
        XCTAssertEqual(straight.frames(from: 1, reduceMotion: false).map(\.time), [1, 1.2, 1.22, 1.3])
    }

    func testTheRingTurnsForeverWhileLoadingAndStopsAfterItFades() throws {
        XCTAssertNil(RadialRotation(model(.remote).frames(from: 1, reduceMotion: false)))
        var model = model(.fetching, progress: 0.5)
        let loading = try XCTUnwrap(RadialRotation(model.frames(from: 1, reduceMotion: false)))
        XCTAssertTrue(loading.isEndless)
        XCTAssertEqual(loading.begin, 0)
        XCTAssertEqual(loading, RadialRotation(model.frames(from: 2, reduceMotion: false)))
        model.set(RadialState(glyph: .play, progress: 0, force: false), animated: true, at: 5, reduceMotion: false)
        let ending = try XCTUnwrap(RadialRotation(model.frames(from: 5, reduceMotion: false)))
        XCTAssertFalse(ending.isEndless)
        XCTAssertEqual(ending.begin, 0)
        XCTAssertEqual(ending.length, 5.34, accuracy: 1e-9)
        XCTAssertNil(RadialRotation(model.frames(from: 6, reduceMotion: false)))
        XCTAssertEqual(RadialRotation.turn, 2, accuracy: 1e-9)
    }

    func testARunningAnimationOnlyTicksAndEverythingElseIsDrawnAtOnce() {
        let playback = RadialPlayback(horizon: 3)
        XCTAssertEqual(playback.update(at: 2, animated: true, relayout: false, drawn: true), .tick)
        XCTAssertEqual(playback.update(at: 2, animated: true, relayout: false, drawn: false), .draw(ticks: true))
        XCTAssertEqual(playback.update(at: 2, animated: true, relayout: true, drawn: true), .draw(ticks: true))
        XCTAssertEqual(playback.update(at: 2, animated: false, relayout: false, drawn: true), .draw(ticks: true))
        XCTAssertEqual(playback.update(at: 3, animated: true, relayout: false, drawn: true), .draw(ticks: false))
        XCTAssertEqual([2.9, 3, 3.1].map(playback.ends), [false, true, true])
        XCTAssertEqual([2.9, 3, 3.1].map(playback.shown), [2.9, 3, 3])
    }

    func testAFadingRingIsDrawnOnceAndFadedByItsLayer() {
        let fading = RadialRingKey(alpha: 0.4, progress: 0.7).layered, full = RadialRingKey(alpha: 1, progress: 0.7).layered, hidden = RadialRingKey(alpha: 0, progress: 0).layered
        XCTAssertEqual(fading.key, RadialRingKey(alpha: 1, progress: 0.7))
        XCTAssertEqual([fading, full, hidden].map(\.opacity), [0.4, 1, 1])
        XCTAssertEqual(full.key, RadialRingKey(alpha: 1, progress: 0.7))
        XCTAssertEqual(hidden.key.alpha, 0)
    }

    func testTheCutRingLeavesOnlyWhenNothingMoves() {
        let ring = RadialRingKey(alpha: 0.5, progress: 0.5), none = RadialRingKey(alpha: 0, progress: 0)
        XCTAssertEqual([ring.mask(resting: true, shown: false), ring.mask(resting: false, shown: false)], [.show, .show])
        XCTAssertEqual([none.mask(resting: true, shown: true), none.mask(resting: true, shown: false)], [.remove, .remove])
        XCTAssertEqual([none.mask(resting: false, shown: true), none.mask(resting: false, shown: false)], [.show, .keep])
    }
}
