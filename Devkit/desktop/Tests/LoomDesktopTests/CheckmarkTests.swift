@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class CheckmarkTests: XCTestCase {
    private let size = CGSize(width: 40, height: 40)

    private func open(_ selected: Bool) throws -> Screen {
        let source = "state on = false\nZStack { Image(\"box\").checkmark(\"tick\").selected(on).frame(width: 20, height: 20) }"
        return try Screen(document: try LoomCompiler.compile(source), title: "", size: size, state: ["on": .bool(selected)])
    }

    private func painted(_ screen: Screen, at time: Double) -> [(name: String, middle: CGPoint, width: Double, alpha: Double)] {
        var log: [(name: String, middle: CGPoint, width: Double, alpha: Double)] = []
        screen.draw { name, canvas, rect in
            log.append((name, canvas.t.apply(CGPoint(x: rect.midX, y: rect.midY)), Double(rect.width) * canvas.t.magnitude, canvas.alpha))
            return true
        }
        screen.frame(size, scale: 1, time: time)
        return log
    }

    func testOnlyASelectedBoxHasItsMark() throws {
        XCTAssertEqual(painted(try open(false), at: 0).map(\.name), ["box"])
        let shown = painted(try open(true), at: 0)
        XCTAssertEqual(shown.map(\.name), ["box", "tick"])
        XCTAssertEqual(shown[1].width, 20, accuracy: 1e-6)
        XCTAssertEqual(shown[1].alpha, 1)
    }

    func testAMarkGrowsInAndShrinksOutAroundTheMiddle() throws {
        let screen = try open(false)
        _ = painted(screen, at: 0)
        for (start, on) in [(1.0, true), (2.0, false)] {
            screen.show(["on": .bool(on)])
            _ = painted(screen, at: start)
            let early = try XCTUnwrap(painted(screen, at: start + 0.04).last), late = try XCTUnwrap(painted(screen, at: start + 0.08).last)
            XCTAssertEqual([early.name, late.name], ["tick", "tick"])
            XCTAssertEqual(early.width < late.width, on)
            XCTAssertEqual(early.alpha < late.alpha, on)
            for mark in [early, late] {
                XCTAssertTrue(mark.alpha > 0 && mark.alpha < 1)
                XCTAssertEqual(mark.middle.x, 20, accuracy: 1e-6)
                XCTAssertEqual(mark.middle.y, 20, accuracy: 1e-6)
            }
            let settled = painted(screen, at: start + 0.5)
            XCTAssertEqual(settled.map(\.name), on ? ["box", "tick"] : ["box"])
            if on { XCTAssertEqual(try XCTUnwrap(settled.last).width, 20, accuracy: 1e-6) }
        }
    }
}
