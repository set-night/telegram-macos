@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ShakeTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let beep = Shakes.beep
    private var beeps = 0

    override func setUp() { Shakes.beep = { self.beeps += 1 } }
    override func tearDown() { Shakes.beep = beep }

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
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func element(_ id: String, in screen: Screen) throws -> Element {
        func find(_ e: Element) -> Element? { e.style.id == id ? e : e.children.lazy.compactMap(find).first }
        return try XCTUnwrap(find(XCTUnwrap(screen.runtime.root)))
    }

    func testAShakeGoesFourTimesThereAndBack() throws {
        for (time, place) in [(0, -3), (0.02, 0), (0.04, 3), (0.06, 0), (0.08, -3), (0.28, 3), (0.3, 0)] as [(Double, Double)] {
            XCTAssertEqual(try XCTUnwrap(Shakes.offset(after: time)), place, accuracy: 1e-9, "\(time)")
        }
        XCTAssertNil(Shakes.offset(after: Shakes.duration))
    }

    func testAShakenViewIsDrawnAsideAndComesBack() throws {
        let child = try open("Rect().fillWidth().fillHeight()")
        let screen = try open("""
        on wrong { ui.shake("box") }
        ZStack(alignment: .topLeading) { Media("screen:child").id("box").frame(width: 50, height: 50).margin(leading: 20, top: 10) }.frame(width: 200, height: 100)
        """)
        screen.embedded = { $0 == "screen:child" ? child : nil }
        func place(at time: Double) -> Double {
            screen.frame(size, scale: 1, time: time)
            return child.placement.tx
        }
        XCTAssertEqual(place(at: 1), 20)
        let frame = try element("box", in: screen).frame
        XCTAssertTrue(screen.runtime.handle("wrong", []))
        XCTAssertEqual(place(at: 2), 17, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(screen.painter.wake), 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(place(at: 2.04), 23, accuracy: 1e-6)
        XCTAssertEqual(try element("box", in: screen).frame, frame)
        XCTAssertTrue(screen.runtime.handle("wrong", []))
        XCTAssertEqual(place(at: 2.2), 17, accuracy: 1e-9)
        XCTAssertEqual(place(at: 2.48), 23, accuracy: 1e-6)
        XCTAssertEqual(place(at: 2.53), 20)
        XCTAssertNil(screen.painter.wake)
        XCTAssertTrue(screen.painter.shakes.isEmpty)
        XCTAssertEqual(beeps, 2)
    }

    func testAnUnknownViewOnlyBeeps() throws {
        let screen = try open("""
        on wrong { ui.shake("missing") }
        on quiet { ui.shake("missing", true) }
        on whole { ui.shakeWhole("missing") }
        Rect().id("box").frame(width: 50, height: 50)
        """)
        for (event, count) in [("wrong", 1), ("quiet", 1), ("whole", 2)] {
            XCTAssertTrue(screen.runtime.handle(event, []))
            screen.frame(size, scale: 1, time: Double(count))
            XCTAssertEqual(beeps, count, event)
            XCTAssertTrue(screen.painter.shakes.isEmpty)
            XCTAssertTrue(screen.painter.shakes.requests.isEmpty)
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
        XCTAssertTrue(screen.runtime.handle("field", []))
        screen.frame(size, scale: 1, time: 1)
        XCTAssertEqual(shaking(), [false, true])
        XCTAssertEqual(beeps, 0)
        XCTAssertTrue(screen.runtime.handle("whole", []))
        screen.frame(size, scale: 1, time: 2)
        XCTAssertEqual(shaking(), [true, false])
        XCTAssertEqual(beeps, 1)
    }

    func testASilentShakeOfACodeShowsTheFirstEmptyCell() throws {
        let screen = try open("""
        state code = "12"
        on wrong { ui.shake("code", true) }
        CodeField(count: 5, code: $code).id("code").frame(width: 200, height: 40)
        """)
        let code = try element("code", in: screen)
        XCTAssertTrue(screen.runtime.handle("wrong", []))
        screen.frame(size, scale: 1, time: 1)
        XCTAssertTrue(screen.painter.field?.element === code)
        XCTAssertEqual(screen.painter.field?.edit.caret, 2)
        XCTAssertNil(screen.painter.shakes.offset(code, at: 1))
        XCTAssertEqual((0..<5).filter { screen.painter.shakes.offset(code, cell: $0, at: 1) != nil }, [2])
    }
}
