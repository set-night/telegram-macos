@testable import LoomDesktop
import LoomCompiler
import XCTest

final class PressLeaveTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100), inside = CGPoint(x: 50, y: 50), outside = CGPoint(x: 150, y: 50)
    private var drawn: [(name: String, alpha: Double)] = []
    private var events: [String] = []

    private func open(_ modifiers: String = "") throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile("""
        HStack(spacing: 0) {
            ZStack { Image("rest").pressImage("down").frame(width: 100, height: 100) }\(modifiers).onTap { emit("tap") }
            Rect().frame(width: 100, height: 100)
        }
        """), title: "", size: size, state: [:])
        screen.clock.uptime = { 0 }
        screen.emitted = { name, _ in
            self.events.append(name)
            return true
        }
        screen.draw { name, canvas, _ in
            self.drawn.append((name, canvas.alpha))
            return true
        }
        _ = paint(screen, 0)
        return screen
    }

    private func paint(_ screen: Screen, _ time: Double) -> (name: String, alpha: Double) {
        drawn = []
        screen.frame(size, scale: 1, time: time)
        return drawn[0]
    }

    private func press(_ screen: Screen) { screen.down(inside, button: 0, clicks: 1, modifiers: 0) }

    func testThePressLookFollowsThePointer() throws {
        let screen = try open()
        press(screen)
        XCTAssertEqual(paint(screen, 1).name, "down")
        XCTAssertEqual(paint(screen, 1).alpha, 0.6, accuracy: 1e-9)
        var time = 1.0
        for leave in [{ screen.move(self.outside, held: true) }, { screen.exit() }] {
            leave()
            time += 1
            XCTAssertEqual(paint(screen, time).name, "rest")
            XCTAssertEqual(paint(screen, time).alpha, 1)
            screen.move(inside, held: true)
            time += 1
            XCTAssertEqual(paint(screen, time).name, "down")
            XCTAssertEqual(paint(screen, time).alpha, 0.6, accuracy: 1e-9)
        }
        screen.up(inside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(paint(screen, time + 1).name, "rest")
        XCTAssertEqual(events, ["tap"])
    }

    func testAReleaseOutsideDoesNotTap() throws {
        let screen = try open()
        press(screen)
        screen.move(outside, held: true)
        screen.up(outside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(paint(screen, 1).alpha, 1)
        XCTAssertEqual(events, [])
    }

    func testALostButtonEndsTheLook() throws {
        let screen = try open()
        press(screen)
        XCTAssertEqual(paint(screen, 1).name, "down")
        screen.move(inside, held: false)
        XCTAssertEqual(paint(screen, 2).name, "rest")
    }

    func testDimmingFadesInAndOut() throws {
        let screen = try open()
        press(screen)
        let entering = paint(screen, 0.025).alpha
        XCTAssertGreaterThan(entering, 0.6)
        XCTAssertLessThan(entering, 1)
        XCTAssertEqual(paint(screen, 0.05).alpha, 0.6, accuracy: 1e-9)
        screen.up(inside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(paint(screen, 0.05).alpha, 0.6, accuracy: 1e-9)
        let leaving = paint(screen, 0.1).alpha
        XCTAssertGreaterThan(leaving, 0.6)
        XCTAssertLessThan(leaving, 1)
        press(screen)
        XCTAssertEqual(paint(screen, 0.1).alpha, leaving, accuracy: 1e-9)
        XCTAssertEqual(paint(screen, 0.2).alpha, 0.6, accuracy: 1e-9)
        screen.up(inside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(paint(screen, 0.41).alpha, 1)
    }

    func testAViewThatDoesNotDimStaysOpaque() throws {
        let screen = try open(".pressOpacity(1)")
        press(screen)
        XCTAssertEqual(paint(screen, 0.02).alpha, 1)
        XCTAssertEqual(paint(screen, 1).alpha, 1)
    }

    func testAPictureAfterAClickDoesNotCatchTheFade() throws {
        func shot(_ steps: [String]) throws -> Data {
            let screen = try Screen(document: LoomCompiler.compile("Rect().fill(\"#FF0000\").fillWidth().fillHeight().onTap {}"), title: "", size: size, state: [:])
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: file) }
            XCTAssertTrue(try Desktop.run(screen, Options(["press.loom"] + steps + ["--shot", file.path])))
            return try Data(contentsOf: file)
        }
        XCTAssertEqual(try shot(["--click", "50,50"]), try shot([]))
        XCTAssertFalse(PressFades.areInstant)
    }

    func testFramesAreRequestedOnlyDuringTheFade() throws {
        var fades = PressFades()
        let e = try XCTUnwrap(open().hit(inside) { $0.style.onTap != nil }?.element)
        XCTAssertTrue(fades.opacity(e, to: 0.6, since: 1, at: 1.04).isRunning)
        XCTAssertFalse(fades.opacity(e, to: 0.6, since: 1, at: 1.06).isRunning)
        XCTAssertTrue(fades.opacity(e, to: 1, since: 2, at: 2.19).isRunning)
        fades.removeSettled(at: 2.19)
        XCTAssertFalse(fades.isEmpty)
        fades.removeSettled(at: 2.21)
        XCTAssertTrue(fades.isEmpty)
    }
}
