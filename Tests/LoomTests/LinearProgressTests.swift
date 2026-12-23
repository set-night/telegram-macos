import Foundation
import XCTest
@testable import LoomCore

final class LinearProgressTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 200, height: 21)

    private func options(_ fields: [String: Value]) -> LoomLinearOptions { LoomLinearOptions(.record(LoomRecord(fields))) }

    private func geometry(_ fields: [String: Value], value: CGFloat = 0.5, height: CGFloat = 4, insets: Insets = Insets(), scale: CGFloat = 2) -> LoomLinearGeometry {
        LoomLinearGeometry(options(fields), value: value, height: height, insets: insets, bounds: bounds, scale: scale)
    }

    func testOptionsReadEveryField() {
        let read = options(["align": "top", "round": true, "radius": 3, "minimum": true, "fetching": 0.5, "preview": 0.7, "scrubber": "dot", "live": false, "scrubUsesControlWidth": true,
                            "ranges": .list([.list([0.1, 0.2]), .list([0.5, 0.2]), .list([1]), 7])])
        XCTAssertEqual(read.align, .top)
        XCTAssertTrue(read.round && read.minimum && !read.live && read.scrubUsesControlWidth)
        XCTAssertEqual([read.radius, read.fetching, read.preview], [3, 0.5, 0.7])
        XCTAssertEqual(read.scrubber, "dot")
        XCTAssertEqual(read.ranges, [0.1..<0.2])
        XCTAssertEqual(LoomLinearOptions(.null).align, .bottom)
        XCTAssertTrue(LoomLinearOptions(.null).live)
        XCTAssertNil(LoomLinearOptions.playback(.record(["offset": 1])))
        XCTAssertEqual(LoomLinearOptions.playback(.record(["duration": 10])), .init(duration: 10))
    }

    func testAlignmentPlacesTheBarInsideThePadding() {
        var insets = Insets()
        insets.leading = 10
        insets.trailing = 30
        XCTAssertEqual(geometry([:], insets: insets).container, CGRect(x: 10, y: 17, width: 160, height: 4))
        XCTAssertEqual(geometry(["align": "top"], insets: insets).container, CGRect(x: 10, y: 0, width: 160, height: 4))
        XCTAssertEqual(geometry(["align": "center"], insets: insets).container.minY, 8.5)
        XCTAssertEqual(geometry(["align": "center"], insets: insets, scale: 1).container.minY, 8)
    }

    func testProgressRoundsDownToPixelsAndKeepsItsMinimum() {
        XCTAssertEqual(geometry([:], value: 0.3349).progress, CGRect(x: 0, y: 0, width: 66.5, height: 4))
        XCTAssertEqual(geometry([:], value: 0).progress.width, 0)
        XCTAssertEqual(geometry(["minimum": true], value: 0).progress.width, 4)
        XCTAssertEqual([geometry([:]).radius, geometry([:]).progressRadius], [0, 0])
        XCTAssertEqual([geometry(["round": true]).radius, geometry(["round": true]).progressRadius], [2, 2])
        XCTAssertEqual(geometry(["round": true, "radius": 0]).progressRadius, 0)
    }

    func testOnlyRangesAroundTheValueAndALaterPreviewAreShown() {
        let fields: [String: Value] = ["fetching": 0.75, "ranges": .list([.list([0.25, 0.75]), .list([0.8, 0.9])]), "preview": 0.6]
        let shown = geometry(fields)
        XCTAssertEqual(shown.fetching.width, 150)
        XCTAssertEqual(shown.ranges, [CGRect(x: 50, y: 0, width: 100, height: 4)])
        XCTAssertEqual(shown.preview?.width, 120)
        XCTAssertNil(geometry(fields, value: 0.6).preview)
        XCTAssertEqual(geometry(fields, value: 0.75).ranges, [])
        XCTAssertNil(geometry(["preview": .double(.nan)], value: 0).preview)
        XCTAssertTrue(options(fields).keepsLayout(from: 0.3, to: 0.5))
        XCTAssertFalse(options(fields).keepsLayout(from: 0.5, to: 0.65))
        XCTAssertFalse(options(fields).keepsLayout(from: 0.7, to: 0.8))
    }

    func testTheScrubberStaysInsideExceptWhilePlaying() {
        let size = CGSize(width: 12, height: 12)
        XCTAssertEqual(geometry([:], value: 0).scrubber(size, in: bounds), CGRect(x: 0, y: 4.5, width: 12, height: 12))
        XCTAssertEqual(geometry([:], value: 1).scrubber(size, in: bounds).minX, 188)
        XCTAssertEqual(geometry([:]).scrubber(size, in: bounds, playedTo: 0).minX, -6)
        XCTAssertEqual(geometry([:]).scrubber(size, in: bounds, playedTo: 1).minX, 194)
    }

    func testScrubbingUsesTheTrackOrTheWholeControl() {
        let track = CGRect(x: 50, y: 0, width: 100, height: 4)
        XCTAssertEqual(LoomLinearGeometry.fraction(atX: 75, in: track), 0.25)
        XCTAssertEqual(LoomLinearGeometry.fraction(atX: 10, in: track), 0)
        XCTAssertEqual(LoomLinearGeometry.fraction(atX: 500, in: track), 1)
        XCTAssertEqual(LoomLinearGeometry.fraction(atX: 5, in: .zero), 0)
        XCTAssertEqual(options([:]).scrubFraction(atX: 75, bounds: bounds, container: track), 0.25)
        XCTAssertEqual(options(["scrubUsesControlWidth": true]).scrubFraction(atX: 75, bounds: bounds, container: track), 0.375)
    }

    func testPlaybackMovesByTheClockAndStopsAtTheEnd() {
        var player = LoomLinearPlayer()
        let run = LoomLinearOptions.Playback(duration: 100, begin: 1000, offset: 20, speed: 2, seek: 1)
        XCTAssertEqual(player.apply(run, at: 1010, attached: false, width: 200), .start(run))
        XCTAssertEqual(player.position(at: 1010), 0.4)
        XCTAssertEqual(player.wait(at: 1010, steps: 100), 0.5)
        XCTAssertEqual(player.wait(at: 1039.75, steps: 100), 0.25)
        XCTAssertTrue(player.isRunning(at: 1039))
        XCTAssertFalse(player.isRunning(at: 1040))
        XCTAssertEqual(player.position(at: 1040), 1)
        XCTAssertNil(player.wait(at: 1040, steps: 100))
        XCTAssertEqual(player.apply(run, at: 1040, attached: false, width: 200), .stop)
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.position(at: 1040), 1)
    }

    func testASmallCorrectionKeepsTheRunAndASeekRestartsIt() {
        var player = LoomLinearPlayer()
        func next(_ offset: Double, seek: Int = 1, speed: Float = 1, attached: Bool = true) -> LoomLinearPlayer.Step {
            player.apply(.init(duration: 100, begin: 10, offset: offset, speed: speed, seek: seek), at: 10, attached: attached, width: 200)
        }
        _ = next(20)
        XCTAssertEqual(next(20.1), .keep)
        XCTAssertEqual(player.position(at: 10), 0.2)
        XCTAssertNotEqual(next(20.1, seek: 2), .keep)
        XCTAssertEqual(player.position(at: 10), 0.201, accuracy: 1e-9)
        XCTAssertNotEqual(next(40, seek: 2), .keep)
        XCTAssertEqual(player.position(at: 10), 0.4)
        XCTAssertNotEqual(next(40, seek: 2, speed: 0), .keep)
        XCTAssertEqual(player.position(at: 99), 0.4)
        XCTAssertNil(player.wait(at: 99, steps: 100))
    }

    func testARunWithoutABeginStartsNowAndContinues() {
        var player = LoomLinearPlayer()
        let run = LoomLinearOptions.Playback(duration: 10)
        _ = player.apply(run, at: 50, attached: false, width: 200)
        XCTAssertEqual(player.position(at: 55), 0.5)
        _ = player.apply(run, at: 55, attached: false, width: 200)
        XCTAssertEqual(player.position(at: 55), 0.5)
    }

    func testWaitsForAFutureBeginAndRunsBackwards() {
        var player = LoomLinearPlayer()
        _ = player.apply(.init(duration: 10, begin: 100), at: 97, attached: false, width: 200)
        XCTAssertEqual(player.position(at: 97), 0)
        XCTAssertEqual(player.wait(at: 97, steps: 100), 3)
        player = LoomLinearPlayer()
        _ = player.apply(.init(duration: 10, begin: 100, offset: 5, speed: -1), at: 100, attached: false, width: 200)
        XCTAssertEqual(player.position(at: 102), 0.3, accuracy: 1e-9)
        XCTAssertNil(player.wait(at: 105, steps: 100))
        XCTAssertEqual(player.position(at: 200), 0)
    }

    func testBrokenPlaybackStaysInsideTheBar() {
        for (duration, offset, speed) in [(0, 0, 1), (-5, 0, 1), (.nan, 1, 1), (.infinity, 1, 1), (10, .nan, 1), (10, .infinity, 1), (10, 1, .nan), (10, 1, .infinity)] as [(Double, Double, Float)] {
            var player = LoomLinearPlayer()
            _ = player.apply(.init(duration: duration, begin: 1, offset: offset, speed: speed), at: 5, attached: false, width: 200)
            XCTAssertTrue((0...1).contains(player.position(at: 6)), "\(duration) \(offset) \(speed)")
            if let wait = player.wait(at: 6, steps: 100) { XCTAssertTrue(wait.isFinite && wait > 0) }
        }
    }
}
