import LoomCompiler
@testable import LoomCore
import XCTest

final class LayoutTraceTests: XCTestCase {
    private func changedFrames(_ meta: String, _ changes: [[String: Value]]) throws -> [Int] {
        let document = try LoomCompiler.compile("""
        \(meta)
        state wide = false
        state dark = false
        state step = 0
        state seen = 0
        VStack(spacing: 0, alignment: .leading) {
            Rect().frame(width: wide ? 80 : 40, height: 20).opacity(dark ? 1 : 0.5)
            Rect().frame(width: 10, height: 10).onChange(of: step) { \(meta.isEmpty ? "seen = step" : "if step > 1 { withAnimation(0.5) { seen = step } }") }
            Rect().frame(width: 10, height: wide ? 30 : 10)
            Rect().frame(width: 10, height: 10)
            Spacer()
        }.fillWidth().fillHeight()
        """)
        let session = LoomLayoutSession(document: document, measurer: FixedMeasurer(), visibleRowsOnly: true), motion = LoomUpdateMotion(document)
        session.updateMotion = motion
        return ([[:]] + changes).map { change in
            for (name, value) in change { session.runtime.set(name, value) }
            _ = session.layout(in: CGSize(width: 200, height: 200))
            XCTAssertNil(session.engine.trace)
            defer { _ = motion.take() }
            return motion.trace.frames.count
        }
    }

    func testOnlyTheFramesALayoutChangesAreRemembered() throws {
        let changes: [[String: Value]] = [["dark": .bool(true)], ["step": .int(1)], ["wide": .bool(true)], [:]]
        XCTAssertEqual(try changedFrames("meta structuralAnimation = 0.3", changes), [0, 0, 0, 4, 0])
    }

    func testDocumentsWithoutUpdateMotionRememberNothing() throws {
        XCTAssertEqual(try changedFrames("", [["dark": .bool(true)], ["step": .int(1)], ["wide": .bool(true)]]), [0, 0, 0, 0])
    }

    func testAnswersStartFromTheFrameThatWasShown() throws {
        let document = try LoomCompiler.compile("""
        state tall = false
        state box = null
        state shown = false
        VStack(spacing: 0, alignment: .leading) {
            Rect().frame(width: 20, height: tall ? 60 : 20).geometry($box).onChange(of: box.height) { if box.height > 20 { withAnimation(0.5) { shown = true } } }
            Rect().frame(width: shown ? 80 : 40, height: 20).id("answer")
            Spacer()
        }.fillWidth().fillHeight()
        """)
        let session = LoomLayoutSession(document: document, measurer: FixedMeasurer(), visibleRowsOnly: true), motion = LoomUpdateMotion(document)
        var kept: CGRect?
        motion.keep = { if $0.style.id == "answer" { kept = $0.frame } }
        session.updateMotion = motion
        func update() -> LoomAnimatedUpdate? {
            let size = CGSize(width: 200, height: 200)
            _ = session.layout(in: size)
            while session.runtime.publishGeometry(feedback: .heldUntilSettled) { _ = session.layout(in: size) }
            return motion.take()
        }
        XCTAssertNil(update())
        session.runtime.set("tall", .bool(true))
        XCTAssertEqual(update()?.curve.duration, 0.5)
        XCTAssertEqual(kept, CGRect(x: 0, y: 20, width: 40, height: 20))
    }
}
