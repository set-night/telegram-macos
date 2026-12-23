@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ShakeTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let beep = Shakes.beep, reducesMotion = LoomStandardLibrary.reduceMotionOverride
    private var beeps = 0
    private var events: [String] = []
    private var drawn: [String: Affine] = [:]

    override func setUp() {
        Shakes.beep = { [unowned self] in beeps += 1 }
        LoomStandardLibrary.reduceMotionOverride = false
    }

    override func tearDown() {
        Shakes.beep = beep
        LoomStandardLibrary.reduceMotionOverride = reducesMotion
    }

    private func open(_ source: String) throws -> Screen {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = """
        [{"name":"ui","summary":"","functions":[
            {"name":"shake","summary":"","kind":"action","access":"user","parameters":["id","silent"],"optional":1},
            {"name":"shakeWhole","summary":"","kind":"action","access":"user","parameters":["id"]}]}]
        """
        for (name, text) in ["screen.loom": "import ui\n" + source, "prelude.loom": "", "TelegramLibraries.json": library] {
            try Data(text.utf8).write(to: folder.appendingPathComponent(name))
        }
        let screen = try Screen(Options([folder.appendingPathComponent("screen.loom").path, "--prelude", folder.appendingPathComponent("prelude.loom").path]))
        screen.clock.uptime = { 0 }
        screen.emitted = { [unowned self] name, _ in
            events.append(name)
            return true
        }
        screen.draw { [unowned self] name, canvas, _ in
            drawn[name] = canvas.t
            return true
        }
        frame(screen, at: 0)
        return screen
    }

    private func openBox() throws -> Screen {
        try open("""
        on wrong { ui.shake("box") }
        ZStack(alignment: .topLeading) {
            Media("picture").id("box").frame(width: 50, height: 50).margin(leading: 20, top: 10).onTap { emit("tap") }
        }.frame(width: 200, height: 100)
        """)
    }

    private func frame(_ screen: Screen, at time: Double) {
        drawn = [:]
        screen.frame(size, scale: 1, time: time)
    }

    private func place(_ name: String) throws -> [Double] {
        let t = try XCTUnwrap(drawn[name], name)
        return [t.a, t.b, t.c, t.d, t.tx, t.ty]
    }

    private func send(_ event: String, to screen: Screen) { XCTAssertTrue(screen.runtime.handle(event, []), event) }

    private func click(_ screen: Screen, _ x: Double) -> [String] {
        events = []
        screen.down(CGPoint(x: x, y: 35), button: 0, clicks: 1, modifiers: 0)
        screen.up(CGPoint(x: x, y: 35), button: 0, clicks: 1, modifiers: 0)
        return events
    }

    private func element(_ id: String, in screen: Screen) throws -> Element {
        func find(_ e: Element) -> Element? { e.style.id == id ? e : e.children.lazy.compactMap(find).first }
        return try XCTUnwrap(find(XCTUnwrap(screen.runtime.root)), id)
    }

    func testAShakeGoesFourTimesThereAndBack() throws {
        for (time, offset) in [(0, -3), (0.02, 0), (0.04, 3), (0.06, 0), (0.08, -3), (0.28, 3), (0.3, 0)] as [(Double, Double)] {
            XCTAssertEqual(try XCTUnwrap(Shakes.offset(after: time)), offset, accuracy: 1e-9, "\(time)")
        }
        XCTAssertEqual(Shakes.duration, 0.32, accuracy: 1e-9)
        XCTAssertNil(Shakes.offset(after: Shakes.duration))
    }

    func testAShakenViewMovesAsksForFramesAndComesToRest() throws {
        let screen = try openBox(), rest = try place("picture"), layout = try element("box", in: screen).frame
        XCTAssertEqual(rest, [1, 0, 0, 1, 20, 10])
        XCTAssertNil(screen.painter.wake)
        send("wrong", to: screen)
        for (time, x) in [(2, 17), (2.02, 20), (2.04, 23), (2.08, 17), (2.28, 23), (2.31, 18.5)] as [(Double, Double)] {
            frame(screen, at: time)
            let moved = try place("picture")
            XCTAssertEqual(moved[4], x, accuracy: 1e-6, "\(time)")
            XCTAssertEqual(moved[5], 10, "\(time)")
            XCTAssertEqual(try XCTUnwrap(screen.painter.wake), 1.0 / 60, accuracy: 1e-9)
            XCTAssertEqual(try element("box", in: screen).frame, layout)
        }
        frame(screen, at: 2.33)
        XCTAssertEqual(try place("picture"), rest)
        XCTAssertNil(screen.painter.wake)
        XCTAssertTrue(screen.painter.shakes.isEmpty)
        XCTAssertEqual(beeps, 1)
    }

    func testAnotherCallStartsAgain() throws {
        let screen = try openBox()
        send("wrong", to: screen)
        frame(screen, at: 2)
        frame(screen, at: 2.18)
        XCTAssertEqual(try place("picture")[4], 20, accuracy: 1e-6)
        send("wrong", to: screen)
        for (time, x) in [(2.2, 17), (2.48, 23), (2.53, 20)] as [(Double, Double)] {
            frame(screen, at: time)
            XCTAssertEqual(try place("picture")[4], x, accuracy: 1e-6, "\(time)")
        }
        XCTAssertNil(screen.painter.wake)
        XCTAssertEqual(beeps, 2)
    }

    func testReducedMotionKeepsTheViewStill() throws {
        let screen = try openBox(), rest = try place("picture")
        LoomStandardLibrary.reduceMotionOverride = true
        send("wrong", to: screen)
        for time in [1, 1.04] {
            frame(screen, at: time)
            XCTAssertEqual(try place("picture"), rest)
            XCTAssertNil(screen.painter.wake)
        }
        XCTAssertEqual(beeps, 1)
        LoomStandardLibrary.reduceMotionOverride = false
        send("wrong", to: screen)
        frame(screen, at: 2)
        XCTAssertNotEqual(try place("picture"), rest)
        LoomStandardLibrary.reduceMotionOverride = true
        frame(screen, at: 2.04)
        XCTAssertEqual(try place("picture"), rest)
        XCTAssertNil(screen.painter.wake)
    }

    func testClicksReachTheRestingPlace() throws {
        let screen = try openBox()
        send("wrong", to: screen)
        frame(screen, at: 2)
        XCTAssertEqual(try place("picture")[4], 17, accuracy: 1e-6)
        XCTAssertEqual(click(screen, 68.5), ["tap"])
        XCTAssertEqual(click(screen, 18.5), [])
    }

    func testClicksReachTheRestingPlaceOfAnEmbeddedScreen() throws {
        let child = try open("""
        HStack(spacing: 0) {
            Media("left").frame(width: 25, height: 50).onTap { emit("left") }
            Media("right").frame(width: 25, height: 50).onTap { emit("right") }
        }
        """)
        let screen = try open("""
        on wrong { ui.shakeWhole("row") }
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) { Media("screen:child").frame(width: 50, height: 50) }.id("row").margin(leading: 20, top: 10)
        }.frame(width: 200, height: 100)
        """)
        screen.embedded = { $0 == "screen:child" ? child : nil }
        frame(screen, at: 1)
        XCTAssertEqual(try place("right")[4], 45)
        XCTAssertEqual(click(screen, 43.5), ["left"])
        send("wrong", to: screen)
        frame(screen, at: 2)
        XCTAssertEqual(try place("right")[4], 42, accuracy: 1e-6)
        XCTAssertEqual(click(screen, 43.5), ["left"])
        XCTAssertEqual(click(screen, 46), ["right"])
        XCTAssertEqual(child.placement.tx, 20, accuracy: 1e-6)
    }

    func testUnknownViewsAndKeyEntriesOnlyBeep() throws {
        let screen = try open("""
        on wrong { ui.shake("missing") }
        on quiet { ui.shake("missing", true) }
        on whole { ui.shakeWhole("missing") }
        on typed { ui.shake("entry") }
        KeyEntry(text: "12", selection: [0, 0]).frame(width: 200, height: 40).id("entry")
        """)
        for (time, event, count) in [(1, "wrong", 1), (2, "quiet", 1), (3, "whole", 2), (4, "typed", 3)] as [(Double, String, Int)] {
            send(event, to: screen)
            frame(screen, at: time)
            XCTAssertEqual(beeps, count, event)
            XCTAssertTrue(screen.painter.shakes.isEmpty, event)
            XCTAssertTrue(screen.painter.shakes.requests.isEmpty, event)
        }
    }

    func testAFormShakesItsFieldAndAWholeViewShakesItself() throws {
        let screen = try open("""
        state name = ""
        on field { ui.shake("form", true) }
        on whole { ui.shakeWhole("form") }
        VStack { Text("Name"); TextField("Name", text: $name).id("name") }.id("form").frame(width: 200, height: 100)
        """)
        let form = try element("form", in: screen), name = try element("name", in: screen)
        func shaking() -> [Bool] { [form, name].map { screen.painter.shakes.offset($0, at: screen.painter.time) != nil } }
        send("field", to: screen)
        frame(screen, at: 1)
        XCTAssertEqual(shaking(), [false, true])
        XCTAssertEqual(beeps, 0)
        send("whole", to: screen)
        frame(screen, at: 2)
        XCTAssertEqual(shaking(), [true, false])
        XCTAssertEqual(beeps, 1)
    }

    func testAWholeGroupShakesEachOfItsViews() throws {
        let screen = try open("""
        on whole { ui.shakeWhole("both") }
        HStack(spacing: 0) {
            Group { Media("a").frame(width: 50, height: 50); Media("b").frame(width: 50, height: 50) }.id("both")
            Media("c").frame(width: 50, height: 50)
        }
        """)
        let rest = try ["a", "b", "c"].map { try place($0)[4] }
        send("whole", to: screen)
        frame(screen, at: 1)
        let moved = try ["a", "b", "c"].map { try place($0)[4] }
        for (offset, expected) in zip(zip(moved, rest).map { $0 - $1 }, [-3.0, -3, 0]) { XCTAssertEqual(offset, expected, accuracy: 1e-6) }
    }

    func testASilentShakeOfACodeMarksItsFirstEmptyCell() throws {
        let screen = try open("""
        state code = "12"
        on wrong { ui.shake("code", true) }
        on clear { code = ""; ui.shake("code", true) }
        on fill { code = "12345"; ui.shake("code", true) }
        CodeField(count: 5, code: $code).id("code").frame(width: 200, height: 40)
        """)
        let code = try element("code", in: screen)
        for (time, event, cells) in [(1, "wrong", [2]), (2, "clear", [0]), (3, "fill", [])] as [(Double, String, [Int])] {
            send(event, to: screen)
            frame(screen, at: time)
            XCTAssertEqual((0..<5).filter { screen.painter.shakes.offset(code, cell: $0, at: time) != nil }, cells, event)
            XCTAssertNil(screen.painter.shakes.offset(code, at: time), event)
            XCTAssertTrue(screen.painter.field?.element === code, event)
            if let cell = cells.first {
                XCTAssertEqual(screen.painter.field?.edit.caret, cell, event)
                XCTAssertEqual(try XCTUnwrap(screen.painter.wake), 1.0 / 60, accuracy: 1e-9, event)
            }
        }
        XCTAssertEqual(beeps, 0)
    }
}
