@testable import LoomDesktop
import LoomCompiler
import XCTest

class ToggleDragTests: XCTestCase {
    var glass: GlassBackend { .flat }

    private let size = CGSize(width: 200, height: 100)
    private let start = CGPoint(x: 40, y: 20)
    private var events: [String] = []

    override func setUp() {
        GlassSetting.requested = glass
        GlassSetting.supported = { true }
    }

    override func tearDown() {
        GlassSetting.requested = nil
        GlassClock.override = nil
    }

    private func open(_ source: String, rightToLeft: Bool = false) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:], rightToLeft: rightToLeft)
        events = []
        screen.emitted = { name, arguments in
            self.events.append(([name] + arguments.map(\.text)).joined(separator: " "))
            return true
        }
        screen.painter.glass.send = { _ in true }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func toggle(on: Bool = false, _ modifiers: String = "") throws -> Screen {
        try open("""
        state on = \(on)
        ZStack(alignment: .topLeading) { Toggle(isOn: $on).frame(width: 80, height: 40).onChange { emit("on", on) }\(modifiers) }
        """)
    }

    private func press(_ screen: Screen, _ p: CGPoint? = nil) { screen.down(p ?? start, button: 0, clicks: 1, modifiers: 0) }

    private func release(_ screen: Screen, _ p: CGPoint) {
        screen.up(p, button: 0, clicks: 1, modifiers: 0)
        screen.frame(size, scale: 1, time: 0)
    }

    private func drag(_ screen: Screen, _ steps: CGFloat...) {
        press(screen)
        for dx in steps { screen.move(CGPoint(x: start.x + dx, y: start.y), held: true) }
        release(screen, CGPoint(x: start.x + (steps.last ?? 0), y: start.y))
    }

    func testTheSwitchEndsOnTheSideOfItsKnob() throws {
        let screen = try toggle()
        drag(screen, -30)
        drag(screen, 5)
        XCTAssertEqual(events, [])
        drag(screen, 30)
        drag(screen, 30)
        XCTAssertEqual(events, ["on true"])
        drag(screen, -30, 0)
        XCTAssertEqual(events, ["on true"])
        drag(screen, -150)
        XCTAssertEqual(events, ["on true", "on false"])
        drag(screen, 2)
        XCTAssertEqual(events, ["on true", "on false", "on true"])
    }

    func testASwitchInAClickableRowFollowsItsKnob() throws {
        let screen = try open("""
        state on = true
        ZStack(alignment: .topLeading) {
            HStack { Toggle(value: on).frame(width: 80, height: 40)\nSpacer() }.frame(width: 200, height: 40).onTap { on = !on; emit("tap", on) }
        }
        """)
        drag(screen, 30)
        XCTAssertEqual(events, [])
        drag(screen, -30)
        XCTAssertEqual(events, ["tap false"])
        press(screen)
        release(screen, start)
        XCTAssertEqual(events, ["tap false", "tap true"])
    }

    func testAMirroredSwitchFollowsThePointer() throws {
        let screen = try open("""
        state on = false
        Toggle(isOn: $on).frame(width: 200, height: 100).onChange { emit("on", on) }
        """, rightToLeft: true)
        let p = CGPoint(x: 100, y: 50)
        for (dx, expected) in [(80.0, []), (-80, ["on true"]), (-80, ["on true"]), (80, ["on true", "on false"])] {
            press(screen, p)
            screen.move(CGPoint(x: p.x + dx, y: p.y), held: true)
            release(screen, CGPoint(x: p.x + dx, y: p.y))
            XCTAssertEqual(events, expected)
        }
    }

    func testEscapeCancelsTheDrag() throws {
        for key in [{ XCTAssertTrue($0.takes("escape", modifiers: 0)) }, { $0.key("escape", modifiers: 0) }] as [(Screen) -> Void] {
            let screen = try toggle()
            press(screen)
            screen.move(CGPoint(x: 80, y: 20), held: true)
            key(screen)
            screen.move(CGPoint(x: 85, y: 20), held: true)
            release(screen, CGPoint(x: 85, y: 20))
            XCTAssertEqual(events, [])
            XCTAssertFalse(screen.takes("escape", modifiers: 0))
        }
    }

    func testAMenuThatOpensEndsTheDrag() throws {
        let screen = try toggle()
        press(screen)
        screen.move(CGPoint(x: 70, y: 20), held: true)
        XCTAssertTrue(screen.showMenu([.string("Reply")]) { _ in })
        XCTAssertNil(screen.painter.toggleDrag?.motion)
        screen.move(CGPoint(x: 190, y: 95), held: true)
        release(screen, CGPoint(x: 190, y: 95))
        XCTAssertEqual(events, [])
        if screen.hostMenu != nil { XCTAssertTrue(screen.takes("escape", modifiers: 0)) }
        XCTAssertNil(screen.hostMenu)
        drag(screen, 30)
        XCTAssertEqual(events, ["on true"])
    }

    func testADisabledSwitchDoesNotChange() throws {
        let screen = try toggle(on: false, ".disabled(true)")
        drag(screen, 30)
        XCTAssertEqual(events, [])
        let row = try open("""
        state on = false
        on lock() { on = true }
        ZStack(alignment: .topLeading) { Toggle(isOn: $on).frame(width: 80, height: 40).disabled(on).onChange { emit("on", on) } }
        """)
        press(row)
        row.move(CGPoint(x: 70, y: 20), held: true)
        row.send("lock")
        row.frame(size, scale: 1, time: 0)
        release(row, CGPoint(x: 70, y: 20))
        XCTAssertEqual(events, [])
    }

    func testTheDragBelongsToTheSwitch() throws {
        let screen = try open("""
        state on = false
        ZStack(alignment: .topLeading) {
            HStack { Toggle(value: on).frame(width: 80, height: 40)\nSpacer() }.frame(width: 200, height: 40)
                .onTap { on = !on; emit("tap", on) }.onDrag { emit("drag", ended) }.onLongPress { emit("hold") }
        }
        """)
        press(screen)
        screen.move(CGPoint(x: 70, y: 20), held: true)
        screen.frame(size, scale: 1, time: 2)
        release(screen, CGPoint(x: 70, y: 20))
        XCTAssertEqual(events, ["tap true"])
    }

    func testTheKnobIsDrawnOnItsWay() throws {
        XCTAssertEqual(ToggleDrag.unit(CGSize(width: 88, height: 24)), 1)
        let screen = try toggle()
        press(screen)
        XCTAssertEqual(screen.painter.toggleDrag?.motion.isDragged, false)
        screen.move(CGPoint(x: 46, y: 20), held: true)
        XCTAssertEqual(screen.painter.toggleDrag?.motion.isOn, false)
        XCTAssertGreaterThan(screen.painter.toggleDrag?.motion.offset ?? 0, 1)
        screen.move(CGPoint(x: 70, y: 20), held: true)
        XCTAssertEqual(screen.painter.toggleDrag?.motion.isOn, true)
        release(screen, CGPoint(x: 70, y: 20))
        XCTAssertNil(screen.painter.toggleDrag?.motion)
    }
}

final class GlassToggleDragTests: ToggleDragTests {
    override var glass: GlassBackend { .gpui }

    func testTheLensSlidesWithTheKnobAndRests() throws {
        var time = 0.0
        GlassClock.override = { time }
        let size = CGSize(width: 44, height: 24)
        let screen = try Screen(document: LoomCompiler.compile("state on = false\nToggle(isOn: $on).frame(width: 44, height: 24)"), title: "", size: size, state: [:])
        screen.painter.glass.send = { _ in true }
        func draw(_ at: Double) {
            time = at
            screen.frame(size, scale: 1, time: at)
        }
        draw(0)
        screen.down(CGPoint(x: 10, y: 12), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 30, y: 12), held: true)
        draw(0.1)
        let lens = try XCTUnwrap(screen.painter.lenses.values.first)
        XCTAssertTrue(lens.lifted)
        draw(3)
        XCTAssertEqual(lens.slid(at: 3), 1, accuracy: 0.01)
        screen.up(CGPoint(x: 30, y: 12), button: 0, clicks: 1, modifiers: 0)
        XCTAssertFalse(lens.lifted)
        XCTAssertGreaterThan(lens.slid(at: 3), 1.05)
        draw(8)
        draw(8)
        XCTAssertTrue(screen.painter.lenses.isEmpty)
    }
}
