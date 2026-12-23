#if LOOM_CAPTURE && (os(Linux) || os(Windows))
import Foundation
import XCTest
@testable import LoomDesktop

final class DocumentTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func write(_ file: String, _ contents: String) throws {
        try contents.write(to: folder.appendingPathComponent(file), atomically: true, encoding: .utf8)
    }

    func testModeRejectsConflictingOptions() throws {
        let path = folder.appendingPathComponent("compose.loom")
        let options = try Options(["--test", path.path, "--filter", "send"])
        XCTAssertEqual(options.tests, path)
        XCTAssertEqual(options.filter, "send")
        XCTAssertFalse(options.home)
        XCTAssertThrowsError(try Options(["--test", path.path, "--shot", "out.png"]))
        XCTAssertThrowsError(try Options([path.path, "--filter", "send"]))
        XCTAssertThrowsError(try Options(["--test", path.path, path.path]))
        XCTAssertThrowsError(try Options(["--bench", "scene", "--test", path.path]))
    }

    private func runFixtures(_ args: [String] = []) throws -> String {
        let options = try Options(["--test", folder.path] + args)
        return try DesktopDocumentTests.run(folder, options: options).summary
    }

    func testDocumentedExampleAndIsolation() throws {
        try write("compose.loom", """
        state text = ""
        VStack(spacing: 8) {
            TextField("Message", text: $text).onTap { emit("send", text) }.id("input")
            Button("Send") { emit("send", text) }.disabled(text == "").id("send")
        }
        """)
        try write("compose.test.loom", """
        test "send disables when empty" {
            set(text: "")
            expect(element("send").disabled)
            tap("send")
            expectEvent("send", count: 0)
            type("input", "Hello")
            expect(state("text") == "Hello")
            focus("send")
            key("return")
            expectEvent("send", args: ["Hello"])
        }
        test "separate state" {
            expect(state("text") == "")
            expectEvent("send", count: 0)
            set(text: "new")
            tap("send")
            expectEvent("send", args: ["new"])
        }
        """)
        XCTAssertEqual(try runFixtures(), "2 passed, 0 failed")
        XCTAssertEqual(try runFixtures(["--filter", "send"]), "1 passed, 0 failed")
        for file in ["compose.loom", "compose.test.loom"] {
            let path = folder.appendingPathComponent(file)
            let report = try DesktopDocumentTests.run(path, options: Options(["--test", path.path]))
            XCTAssertEqual(report.passed, 2)
            XCTAssertEqual(report.failed, 0)
        }
    }

    func testVirtualTimeAndLibraryCalls() throws {
        try write("timed.loom", """
        import haptic
        state ticks = 0
        state status = "idle"
        on ready(label) { status = status + label }
        on start() {
            haptic.tap("levelChange")
            after(0.2) { status = status + " timer" }
            every(0.1) { ticks += 1 }
        }
        Text(status)
        """)
        try write("timed.mock.json", """
        {"libraries":{"haptic.tap":{"replies":[
          {"handler":"ready","args":[" late"],"delayMs":480},
          {"handler":"ready","args":[" first"],"delayMs":200}
        ]}}}
        """)
        try write("timed.test.loom", """
        test "timers" {
            handle("start")
            expectCall("haptic.tap", args: ["levelChange"], count: 1)
            expect(ticks == 0)
            advance(199)
            expect(ticks == 1 && status == "idle")
            advance(1)
            expect(ticks == 2 && status == "idle first timer")
            advance(800)
            expect(ticks == 10 && status == "idle first timer late")
        }
        """)
        XCTAssertEqual(try runFixtures(), "1 passed, 0 failed")
    }

    func testMockFormatsSetupAndSelection() throws {
        try write("first.loom", """
        state title = "base"
        Text(title).fillWidth().id("caption")
        """)
        try write("first.mock.json", """
        {"width":330,"scenarios":{"offline":{"state":{"title":"offline"},"direction":"rtl","theme":"dark"}}}
        """)
        try write("first.test.loom", """
        test "direct" { scenario("offline"); expect(title == "offline" && element("caption").frame.width == 330) }
        test "from cli" { expect(title == "offline") }
        """)
        try write("second.loom", """
        state value = 1
        Text("item").fillWidth().id("item")
        """)
        try write("second.mock.loom", """
        scenario "offline" { state(value: 3) }
        """)
        try write("second.test.loom", """
        test "other mock" { fixture("offline"); expect(value == 3 && element("item").frame.width == 400) }
        """)
        XCTAssertEqual(try runFixtures(["--scenario", "offline"]), "3 passed, 0 failed")
        XCTAssertThrowsError(try runFixtures(["--filter", "absent"])) {
            XCTAssertEqual(String(describing: $0), "no tests matched absent")
        }
    }

    func testMenuAndSegmentSelection() throws {
        try write("actions.loom", """
        state selected = 0
        state opened = false
        VStack {
            Segments(titles: ["One", "Two"], binding: $selected).id("tabs")
            Text("menu").onMenu { opened = true }.id("other")
        }
        """)
        try write("actions.test.loom", """
        test "other actions" {
            select("tabs", 1)
            expect(selected == 1)
            menu("other", x: 2, y: 4)
            expect(opened)
        }
        """)
        XCTAssertEqual(try runFixtures(), "1 passed, 0 failed")
    }

    func testAFrameUsesLayoutCoordinatesWhenItsListScrolls() throws {
        try write("links.loom", #"""
        ScrollView {
            List(spacing: 0) {
                for i in range(0, 60) key i {
                    ZStack { Text("Link").frame(width: 100, height: 40).scale(0.5).id("link-\(i)") }
                        .fillWidth().frame(height: 40).sticky(i == 0)
                }
            }
        }.fillWidth().fillHeight().id("scroll")
        """#)
        try write("links.test.loom", """
        test "a scaled row keeps its frame" {
            expect(element("link-2").frame.width == 100 && element("link-2").frame.height == 40)
            scroll(40, id: "scroll")
            expect(element("link-2").visible && element("link-2").frame.y == element("scroll").frame.y + 40)
        }
        """)
        XCTAssertEqual(try runFixtures(), "1 passed, 0 failed")
    }

    func testLazyRowsAndReordering() throws {
        try write("rows.loom", #"""
        import scroll
        state items = []
        state archived = 0
        on jump() { scroll.to("list", "bottom") }
        ScrollView {
            List {
                for it in items key it {
                    Text("Row \(it)").frame(height: 30).fillWidth().id("row-\(it)")
                        .reveal(leading: [["id": "archive", "title": "Archive"]]) { archived = it }
                }.onMove { emit("moved", from, to) }
            }
        }.id("list").grow()
        """#)
        try write("rows.mock.json", #"{"state":{"items":[\#((1...300).map(String.init).joined(separator: ","))]}}"#)
        try write("rows.test.loom", """
        test "row 280 of 300 exists only near the end" {
            expect(element("row-1").exists && !element("row-280").exists)
            scroll(100000, id: "list")
            expect(element("row-300").visible && element("row-280").exists && !element("row-1").exists)
        }
        test "scroll actions finish without advancing timers" {
            handle("jump")
            expectCall("scroll.to", args: ["list", "bottom"])
            expect(element("row-300").visible)
        }
        test "gestures" {
            swipe("row-1", "archive")
            expect(archived == 1)
            move("row-2", to: 0)
            expectEvent("moved", args: [1, 0])
        }
        """)
        XCTAssertEqual(try runFixtures(), "3 passed, 0 failed")
    }

    func testFailureLocationsAndContinuationAfterCompilationFails() throws {
        try write("bad.loom", "VStack {")
        try write("bad.test.loom", #"test "compile" { expect(true) }"#)
        try write("good.loom", """
        state n = 7
        Button("Offscreen") { n = 1 }.offset(y: 900).id("button")
        """)
        try write("good.test.loom", """
        test "wrong" {
            expect(n == 8)
        }
        test "unsupported" { wobble("button") }
        test "missing" { tap("absent") }
        test "outside" { tap("button") }
        test "valid" { expect(n == 7) }
        """)
        let summary = try runFixtures()
        for fragment in ["1 passed, 5 failed", "bad.test.loom did not run, the screen does not compile",
                         "good.test.loom:2 wrong: expectation failed: n == 8: n is 7, expected 8", "unknown test command wobble",
                         "cannot tap #absent: no element has this id", "cannot tap #button:", "scroll to it"] {
            XCTAssertTrue(summary.contains(fragment), summary)
        }
    }
}
#endif
