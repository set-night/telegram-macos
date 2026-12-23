import LoomCore
import LoomGeometry
import XCTest
@testable import LoomUI

final class ShaderModelTests: XCTestCase {
    private let size = CGSize(width: 10, height: 5)
    private let linear = LoomCurve(kind: .timing("linear"), duration: 1, delay: 0)

    private func request(_ name: String = "wave", _ fields: [String: Value] = [:]) -> LoomShaderRequest {
        LoomShaderRequest(.record(LoomRecord(fields.merging(["value": .string(name)]) { $1 })))
    }

    private func arguments(_ first: Float) -> [Float] { [first] + [Float](repeating: 0, count: 31) }

    private func drawn(_ request: LoomShaderRequest, _ first: Float = 0) -> LoomShaderModel {
        var model = LoomShaderModel()
        _ = model.apply(request, arguments: arguments(first), curve: nil)
        model.captured(1)
        model.drew(size: size)
        return model
    }

    private func refresh(_ model: inout LoomShaderModel, size: CGSize? = nil, hasTexture: Bool = true, isTooLarge: Bool = false, signature: Int = 1) -> LoomShaderModel.Step {
        model.refresh(size: size ?? self.size, hasTexture: hasTexture, isTooLarge: isTooLarge) { signature }
    }

    func testAShaderTakesItsLookFromTheRequest() {
        var model = LoomShaderModel()
        XCTAssertEqual(model.arguments.count, 32)
        let change = model.apply(request("wave", ["fill": .bool(true), "still": .bool(true), "animated": .bool(true)]), arguments: arguments(3), curve: nil)
        XCTAssertFalse(change.moves)
        XCTAssertTrue(change.startsOrStops)
        XCTAssertEqual(model.name, "wave")
        XCTAssertEqual(model.arguments, arguments(3))
        XCTAssertEqual([model.fill, model.still, model.animated], [true, true, true])
        XCTAssertFalse(model.apply(request("wave", ["fill": .bool(true), "still": .bool(true), "animated": .bool(true)]), arguments: arguments(3), curve: nil).startsOrStops)
        XCTAssertTrue(model.apply(request(), arguments: arguments(3), curve: nil).startsOrStops)
        XCTAssertEqual([model.fill, model.still, model.animated], [false, false, false])
    }

    func testOnlyAChangeDrawsAgain() {
        let plain = drawn(request(), 1)
        func needsDraw(_ request: LoomShaderRequest, _ first: Float = 1) -> Bool {
            var model = plain
            _ = model.apply(request, arguments: arguments(first), curve: nil)
            return model.needsDraw
        }
        XCTAssertFalse(plain.needsDraw)
        XCTAssertFalse(needsDraw(request()))
        XCTAssertTrue(needsDraw(request("tint")))
        XCTAssertTrue(needsDraw(request(), 2))
        XCTAssertTrue(needsDraw(request("wave", ["fill": .bool(true)])))
        XCTAssertTrue(needsDraw(request("wave", ["still": .bool(true)])))
        XCTAssertFalse(needsDraw(request("wave", ["animated": .bool(true)])))
    }

    func testAChangedShaderKeepsItsTexture() {
        var fresh = LoomShaderModel()
        _ = fresh.apply(request(), arguments: arguments(1), curve: nil)
        fresh.change()
        fresh.drew(size: size)
        XCTAssertFalse(fresh.keepsTexture, "drawn once, it is not expected to change")
        XCTAssertEqual(fresh.draws, 1)
        var changed = fresh
        _ = changed.apply(request(), arguments: arguments(2), curve: nil)
        XCTAssertTrue(changed.keepsTexture)
        var invalid = LoomShaderModel()
        invalid.invalidate()
        XCTAssertTrue(invalid.isDynamic)
        XCTAssertTrue(drawn(request("wave", ["fill": .bool(true)])).keepsTexture)
        XCTAssertTrue(drawn(request("wave", ["animated": .bool(true)])).keepsTexture)
        XCTAssertFalse(drawn(request("wave", ["still": .bool(true)])).keepsTexture)
    }

    func testArgumentsMoveWhenTheRequestAsksForIt() {
        let moving = request("wave", ["animatesArgs": .bool(true)])
        var model = LoomShaderModel()
        XCTAssertFalse(model.apply(moving, arguments: arguments(1), curve: linear).moves)
        XCTAssertFalse(model.apply(moving, arguments: arguments(2), curve: linear).moves, "nothing is shown yet")
        XCTAssertNil(model.curve(linear))
        model.drew(size: size)
        XCTAssertFalse(model.apply(moving, arguments: arguments(2), curve: linear).moves)
        XCTAssertTrue(model.apply(moving, arguments: arguments(6), curve: linear).moves)
        XCTAssertEqual(model.shownArguments[0], 2)
        model.drew(size: size)
        model.step(0.25)
        XCTAssertTrue(model.needsDraw)
        XCTAssertEqual(model.shownArguments[0], 3, accuracy: 1e-5)
        XCTAssertEqual(model.arguments[0], 6)
        XCTAssertTrue(model.apply(moving, arguments: arguments(5), curve: linear).moves)
        XCTAssertEqual(model.shownArguments[0], 3, accuracy: 1e-5, "it goes on from what is shown")
        model.step(0.5)
        XCTAssertEqual(model.shownArguments[0], 4, accuracy: 1e-5)
        XCTAssertTrue(model.isMoving)
        model.step(0.5)
        XCTAssertFalse(model.isMoving)
        XCTAssertEqual(model.shownArguments, arguments(5))
        for (next, curve) in [(request(), linear), (moving, nil), (request("tint", ["animatesArgs": .bool(true)]), linear), (request("wave", ["animatesArgs": .bool(true), "fill": .bool(true)]), linear)] as [(LoomShaderRequest, LoomCurve?)] {
            var jump = model
            XCTAssertTrue(jump.apply(moving, arguments: arguments(1), curve: linear).moves)
            XCTAssertFalse(jump.apply(next, arguments: arguments(9), curve: curve).moves)
            XCTAssertFalse(jump.isMoving)
            XCTAssertEqual(jump.shownArguments[0], 9)
        }
    }

    func testAPointerChangesOnlyItsSlot() {
        var model = drawn(request(), 1)
        XCTAssertFalse(model.point([1, 0, 0, 0], slot: 0, passesChanged: false))
        XCTAssertFalse(model.needsDraw)
        XCTAssertTrue(model.point([1, 0, 0, 0], slot: 0, passesChanged: true))
        XCTAssertTrue(model.needsDraw)
        XCTAssertTrue(model.isDynamic)
        XCTAssertTrue(model.point([4, 5, 6, 7], slot: 1, passesChanged: false))
        XCTAssertEqual(Array(model.arguments.prefix(9)), [1, 0, 0, 0, 4, 5, 6, 7, 0])
    }

    func testAFillIsDrawnAgainForAnotherSize() {
        var model = drawn(request("wave", ["fill": .bool(true)]))
        XCTAssertEqual(refresh(&model, hasTexture: false, signature: 9), .wait, "a fill has no content")
        XCTAssertEqual(refresh(&model, size: CGSize(width: 11, height: 5)), .draw)
        model.drew(size: CGSize(width: 11, height: 5))
        XCTAssertEqual(refresh(&model, size: CGSize(width: 11, height: 5)), .wait)
        model.redraw()
        XCTAssertEqual(refresh(&model, size: CGSize(width: 11, height: 5)), .draw)
        XCTAssertFalse(model.needsCapture)
    }

    func testContentIsCapturedWhenItChangesOrIsGone() {
        var model = drawn(request())
        XCTAssertEqual(refresh(&model), .wait)
        XCTAssertEqual(refresh(&model, hasTexture: false), .wait, "nothing to draw needs no content")
        XCTAssertEqual(refresh(&model, size: CGSize(width: 99, height: 5)), .wait, "the signature has the size")
        model.redraw()
        XCTAssertEqual(refresh(&model), .draw)
        XCTAssertFalse(model.needsCapture)
        XCTAssertEqual(refresh(&model, hasTexture: false), .capture)
        XCTAssertTrue(model.needsCapture)
        model.captured(2)
        XCTAssertFalse(model.needsCapture)
        model.drew(size: size)
        XCTAssertEqual(refresh(&model), .capture)
        XCTAssertEqual(refresh(&model, signature: 2), .wait)
        model.captured(2)
        XCTAssertTrue(model.requestCapture(width: 10, height: 5))
        XCTAssertTrue(model.needsCapture)
        var fill = drawn(request("wave", ["fill": .bool(true)]))
        _ = fill.apply(request(), arguments: arguments(0), curve: nil)
        fill.drew(size: size)
        XCTAssertEqual(refresh(&fill), .capture, "a fill leaves no signature behind")
    }

    func testAViewTooLargeToCaptureWaitsForAnotherSize() {
        XCTAssertTrue(LoomShaderModel.canCapture(width: 8192, height: 8192))
        XCTAssertFalse(LoomShaderModel.canCapture(width: 8193, height: 1))
        XCTAssertFalse(LoomShaderModel.canCapture(width: 1, height: 8193))
        var model = LoomShaderModel()
        _ = model.apply(request(), arguments: arguments(1), curve: nil)
        XCTAssertEqual(refresh(&model, hasTexture: false, isTooLarge: true), .capture, "it is looked at once")
        model.captured(1)
        XCTAssertFalse(model.requestCapture(width: 10_000, height: 40))
        XCTAssertFalse(model.needsCapture)
        XCTAssertEqual(refresh(&model, hasTexture: false, isTooLarge: true), .wait)
        XCTAssertFalse(model.needsCapture)
        XCTAssertTrue(model.needsDraw, "it is still to be drawn")
        XCTAssertEqual(refresh(&model, hasTexture: false, signature: 2), .capture, "a smaller view is captured again")
        XCTAssertTrue(model.needsCapture)
        model.captured(2)
        XCTAssertEqual(refresh(&model, signature: 2), .draw)
        XCTAssertEqual(refresh(&model, isTooLarge: true, signature: 2), .draw, "a captured texture is still drawn")
        var fill = drawn(request("wave", ["fill": .bool(true)]))
        fill.redraw()
        XCTAssertEqual(refresh(&fill, hasTexture: false, isTooLarge: true), .draw, "a fill needs no capture")
    }

    func testWhereAShaderIsDrawn() {
        func output(_ fields: [String: Value], isManual: Bool = false) -> LoomShaderModel.Output { drawn(request("wave", fields)).output(isManual: isManual) }
        XCTAssertEqual(output([:]), .once)
        XCTAssertEqual(output(["still": .bool(true)]), .still)
        XCTAssertEqual(output(["animated": .bool(true)]), .live)
        XCTAssertEqual(output(["animated": .bool(true), "still": .bool(true)]), .live)
        XCTAssertEqual(output(["animated": .bool(true)], isManual: true), .once)
        XCTAssertEqual(output(["animated": .bool(true), "still": .bool(true)], isManual: true), .still)
    }

    func testOneLiveFrameAtATime() {
        var model = drawn(request("wave", ["animated": .bool(true)]))
        XCTAssertTrue(model.beginLiveFrame())
        XCTAssertFalse(model.needsDraw)
        XCTAssertFalse(model.beginLiveFrame())
        XCTAssertTrue(model.needsDraw, "the skipped frame is drawn later")
        model.endLiveFrame()
        XCTAssertTrue(model.beginLiveFrame())
    }

    func testThreeSlowFramesInARowTurnAShaderOff() {
        XCTAssertEqual(LoomShaderWatchdog.budget(trusted: true), 0.008)
        XCTAssertEqual(LoomShaderWatchdog.budget(trusted: false), 0.002)
        var watchdog = LoomShaderWatchdog()
        XCTAssertEqual([0.009, 0.009, 0, -1, 0.008, 0.009, 0.009].map { watchdog.trips(after: $0) }, Array(repeating: false, count: 7))
        XCTAssertFalse(watchdog.trips(after: 0), "a frame without a time says nothing")
        XCTAssertTrue(watchdog.trips(after: 0.009))
        watchdog = LoomShaderWatchdog()
        watchdog.budget = 0.002
        XCTAssertEqual([0.003, 0.003, 0.003].map { watchdog.trips(after: $0) }, [false, false, true])
    }

    func testAPausedShaderGoesOnWhereItStopped() {
        var playback = LoomShaderPlayback(start: 10)
        XCTAssertEqual(playback.time(at: 12), 2)
        playback.resume(at: 13)
        XCTAssertEqual(playback.time(at: 13), 3)
        playback.pause(at: 14)
        playback.pause(at: 16)
        XCTAssertEqual(playback.time(at: 20), 4)
        playback.resume(at: 20)
        XCTAssertEqual(playback.time(at: 21), 5)
        playback.pause(at: 22)
        XCTAssertEqual(playback.time(at: 30), 6)
        playback.resume(at: 30)
        XCTAssertEqual(playback.time(at: 31), 7)
    }

    func testATweenWaitsForItsDelayAndEnds() {
        var tween = LoomShaderTween<String>()
        tween.step(1)
        XCTAssertNil(tween.progress)
        tween.begin(from: "a", curve: LoomCurve(kind: .timing("linear"), duration: 1, delay: 0.5))
        XCTAssertEqual(tween.progress?.start, "a")
        tween.step(1)
        XCTAssertTrue(tween.isMoving)
        tween.begin(from: "b", curve: LoomCurve(kind: .timing("linear"), duration: 1, delay: 0.5))
        tween.step(1.25)
        XCTAssertTrue(tween.isMoving, "a new start begins at zero")
        tween.step(0.25)
        XCTAssertFalse(tween.isMoving)
        XCTAssertNil(tween.progress)
        XCTAssertNil(tween.start)
    }
}
