@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class PinnedHeaderTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)
    private var events: [String] = []

    private static func list(_ modifiers: String = ".sticky()", header: String = ".onTap { emit(\"header\", row.id) }", tail: String = "", row: String = "") -> String {
        """
        state rows = []
        ScrollView {
            List(spacing: 0) {
                for row in rows key row.id {
                    if row.head { ZStack { Image("head-\\(row.id)").fillWidth().fillHeight() }.fillWidth().frame(height: 30)\(header)\(modifiers).id("head-\\(row.id)") }
                    else { ZStack { Image("row-\\(row.id)").fillWidth().fillHeight() }.fillWidth().frame(height: 40).onTap { emit("row", row.id) }\(row).id("row-\\(row.id)") }
                }
                \(tail)
            }
        }.fillWidth().fillHeight()
        """
    }

    private static func rows(_ sections: Int = 6, _ count: Int = 5) -> [String: Value] {
        ["rows": .list((0..<sections).flatMap { section in (0...count).map { .record(["id": .int(section * 100 + $0), "head": .bool($0 == 0)]) } })]
    }

    private func open(_ source: String, _ state: [String: Value] = PinnedHeaderTests.rows()) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: state)
        screen.emitted = { name, values in
            self.events.append(([name] + values.map(\.text)).joined(separator: " "))
            return true
        }
        events = []
        _ = paint(screen)
        return screen
    }

    private func paint(_ screen: Screen, at offset: CGFloat = 0, time: Double = 0) -> [(name: String, y: Int)] {
        screen.change(0) { $0.root.scrollOffset.y = offset }
        var drawn: [(name: String, y: Int)] = []
        screen.draw { name, canvas, rect in
            drawn.append((name, Int(canvas.t.bounds(rect).minY.rounded())))
            return true
        }
        screen.frame(size, scale: 1, time: time)
        return drawn
    }

    private func click(_ screen: Screen, _ y: Double, x: Double = 50, button: UInt32 = 0) {
        screen.down(CGPoint(x: x, y: y), button: button, clicks: 1, modifiers: 0)
        screen.up(CGPoint(x: x, y: y), button: button, clicks: 1, modifiers: 0)
    }

    func testTheHeaderIsDrawnOnceOverTheRowsAndIsPushedOff() throws {
        let screen = try open(Self.list())
        for (offset, name, y) in [(0, "row-104", nil), (100, "head-0", 0), (199, "head-0", 0), (210, "head-0", -10), (229, "head-0", -29), (240, "head-100", 0)] as [(Int, String, Int?)] {
            let drawn = paint(screen, at: CGFloat(offset))
            if let y {
                XCTAssertEqual(drawn.last?.name, name, "\(offset)")
                XCTAssertEqual(drawn.last?.y, y, "\(offset)")
            }
            XCTAssertEqual(Set(drawn.map(\.name)).count, drawn.count, "\(offset)")
        }
        XCTAssertEqual(paint(screen).first { $0.name == "head-0" }?.y, 0)
    }

    func testClicksReachTheHeaderAndNotTheRowsUnderIt() throws {
        let screen = try open(Self.list())
        _ = paint(screen, at: 100)
        click(screen, 10)
        click(screen, 35)
        XCTAssertEqual(events, ["header 0", "row 3"])
        events = []
        _ = paint(screen, at: 215)
        click(screen, 10)
        click(screen, 20)
        XCTAssertEqual(events, ["header 0", "header 100"])
        let plain = try open(Self.list(header: ""))
        _ = paint(plain, at: 100)
        click(plain, 10)
        XCTAssertEqual(events, [])
        click(plain, 35)
        XCTAssertEqual(events, ["row 3"])
    }

    func testHoverReachesTheHeaderAndNotTheRowsUnderIt() throws {
        let screen = try open(Self.list(header: ".onHover { emit(\"header\", row.id, hovering) }", row: ".onHover { emit(\"over\", row.id, hovering) }"))
        _ = paint(screen, at: 100)
        events = []
        screen.move(CGPoint(x: 50, y: 10), held: false)
        XCTAssertEqual(events, ["header 0 true"])
        screen.move(CGPoint(x: 50, y: 35), held: false)
        XCTAssertEqual(Set(events.dropFirst()), ["header 0 false", "over 3 true"])
    }

    func testAClickBesideTheLabelOfAClearHeaderReachesTheRow() throws {
        let screen = try open("""
        state rows = []
        ScrollView {
            List(spacing: 0) {
                for row in rows key row.id {
                    if row.head { HStack(spacing: 0) { Rect().fill(.red).frame(width: 60, height: 30); Spacer() }.fillWidth().sticky() }
                    else { Rect().fillWidth().frame(height: 40).onTap { emit("row", row.id) } }
                }
            }
        }.fillWidth().fillHeight()
        """)
        _ = paint(screen, at: 100)
        click(screen, 5)
        XCTAssertEqual(events, [])
        click(screen, 5, x: 150)
        XCTAssertEqual(events, ["row 2"])
    }

    func testAClickBesideTheTextOfAWideHeaderReachesTheRow() throws {
        prepareDesktopText()
        let screen = try open("""
        state rows = []
        ScrollView {
            List(spacing: 0) {
                for row in rows key row.id {
                    if row.head { Text("Head").fillWidth().frame(height: 30).sticky() }
                    else { Rect().fillWidth().frame(height: 40).onTap { emit("row", row.id) } }
                }
            }
        }.fillWidth().fillHeight()
        """)
        _ = paint(screen, at: 100)
        click(screen, 15, x: 5)
        XCTAssertEqual(events, [])
        click(screen, 15, x: 150)
        XCTAssertEqual(events, ["row 3"])
    }

    func testAnInvisibleHeaderLetsClicksThrough() throws {
        let screen = try open(Self.list(header: ".opacity(0)"))
        _ = paint(screen, at: 100)
        click(screen, 5)
        XCTAssertEqual(events, ["row 2"])
    }

    func testAFixedHeaderStaysOverWhatFollowsInItsList() throws {
        let tail = "ZStack { Image(\"tail\").fillWidth().fillHeight() }.fillWidth().frame(height: 900).onTap { emit(\"tail\") }"
        let screen = try open(Self.list(".sticky(\"fixed\")", tail: tail), Self.rows(1))
        let drawn = paint(screen, at: 400)
        XCTAssertEqual(drawn.map(\.name).suffix(2), ["tail", "head-0"])
        XCTAssertEqual(drawn.last?.y, 0)
        click(screen, 10)
        click(screen, 35)
        XCTAssertEqual(events, ["header 0", "tail"])
    }

    func testAHeaderStaysOverRaisedRows() throws {
        let screen = try open(Self.list(row: ".zIndex(row.id % 3)"))
        for (offset, name, y) in [(100, "head-0", 0), (210, "head-0", -10), (240, "head-100", 0)] {
            let drawn = paint(screen, at: CGFloat(offset))
            XCTAssertEqual(drawn.last?.name, name, "\(offset)")
            XCTAssertEqual(drawn.last?.y, y, "\(offset)")
            XCTAssertEqual(Set(drawn.map(\.name)).count, drawn.count, "\(offset)")
        }
        click(screen, 10)
        click(screen, 35)
        XCTAssertEqual(events, ["header 100", "row 101"])
    }

    func testAHeaderStaysOverRowsThatBendAtTheBottom() throws {
        let screen = try open(Self.list() + ".bendsBottom()")
        for (offset, name, y) in [(100, "head-0", 0), (210, "head-0", -10), (240, "head-100", 0)] {
            let drawn = paint(screen, at: CGFloat(offset))
            XCTAssertEqual(drawn.last?.name, name, "\(offset)")
            XCTAssertEqual(drawn.last?.y, y, "\(offset)")
        }
        click(screen, 10)
        XCTAssertEqual(events, ["header 100"])
    }

    func testAPinnedHeaderTiltsTowardThePointer() throws {
        let screen = try open(Self.list(header: ".pointerTransform(parallaxX: 40, raw: true)"))
        _ = paint(screen, at: 100)
        screen.move(CGPoint(x: 150, y: 15), held: false)
        for frame in 1...300 { _ = paint(screen, at: 100, time: Double(frame) / 60) }
        let painter = screen.painter, header = try XCTUnwrap(screen.runtime.lazyForEaches.first?.pinnedHeader?.row.layoutChildren.first)
        XCTAssertEqual(try XCTUnwrap(painter.tilts.tilt(header, painter.palette, painter.type.generation)).matrix?.tx ?? 0, 20, accuracy: 1e-6)
    }

    func testAClickBeforeTheNextFrameUsesTheNewOffset() throws {
        let screen = try open(Self.list())
        _ = paint(screen, at: 100)
        screen.change(0) { $0.root.scrollOffset.y = 120 }
        click(screen, 10)
        XCTAssertEqual(events, ["header 0"])
    }

    func testAPressInTheHeaderGetsLocalPoints() throws {
        let screen = try open(Self.list(header: ".onTap { emit(\"at\", x, y) }.onMenu { emit(\"menu\", row.id) }"))
        _ = paint(screen, at: 100)
        click(screen, 12)
        click(screen, 12, button: 1)
        XCTAssertEqual(events, ["at 50 12", "menu 0"])
    }

    func testAccessibilityReportsThePinnedFrame() throws {
        let screen = try open(Self.list(header: ".onTap { emit(\"header\", row.id) }.accessibilityLabel(\"Section\")"))
        _ = paint(screen, at: 100)
        let node = try XCTUnwrap(screen.accessNodes().first { $0.element.style.id == "head-0" })
        XCTAssertEqual(node.frame, CGRect(x: 0, y: 0, width: 200, height: 30))
        screen.perform(node, .press, value: 0, text: "")
        XCTAssertEqual(events, ["header 0"])
    }

    func testAJumpShowsAFarHeaderInTheFirstFrame() throws {
        let screen = try open(Self.list(), Self.rows(4, 900))
        for (offset, name) in [(20_000, "head-0"), (50_000, "head-100"), (20_400, "head-0")] {
            let last = try XCTUnwrap(paint(screen, at: CGFloat(offset)).last)
            XCTAssertEqual(last.name, name)
            XCTAssertEqual(last.y, 0)
        }
    }

    func testAFixedHeaderCoversTheNextOne() throws {
        let screen = try open(Self.list(".sticky(\"fixed\")"))
        let drawn = paint(screen, at: 210)
        XCTAssertEqual(drawn.last?.name, "head-0")
        XCTAssertEqual(drawn.last?.y, 0)
        XCTAssertEqual(paint(screen, at: 231).last?.name, "head-100")
    }

    func testADragOnThePinnedHeaderDoesNotMoveTheRowUnderIt() throws {
        let screen = try open("""
        state rows = []
        ScrollView {
            List(spacing: 0) {
                for row in rows key row.id { Rect().fillWidth().frame(height: row.head ? 30 : 40).sticky(row.head).id(row.id) }.onMove { emit("move", from, to) }
            }
        }.fillWidth().fillHeight()
        """)
        _ = paint(screen, at: 100)
        screen.down(CGPoint(x: 50, y: 10), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 50, y: 90), held: true)
        XCTAssertNil(screen.painter.reorder)
        screen.up(CGPoint(x: 50, y: 90), button: 0, clicks: 1, modifiers: 0)
        screen.down(CGPoint(x: 50, y: 50), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 50, y: 90), held: true)
        XCTAssertNotNil(screen.painter.reorder)
    }

    func testOnlyListsWithHeadersAreSearchedForOne() throws {
        func list(_ modifier: String) -> String {
            "List(spacing: 0) { for row in rows key row.id { Rect().fillWidth().frame(height: 40)\(modifier).onTap { emit(\"row\", row.id) } } }"
        }
        func searches(_ lists: String) throws -> Int {
            let screen = try open("state rows = []\nScrollView { VStack(spacing: 0) { \(lists) } }.fillWidth().fillHeight()")
            let before = screen.painter.headers.searches
            for offset in [0, 100, 140] { _ = paint(screen, at: CGFloat(offset)) }
            click(screen, 10)
            XCTAssertEqual(events.count, 1)
            return screen.painter.headers.searches - before
        }
        let sticky = try searches(list(".sticky(row.head)"))
        XCTAssertGreaterThan(sticky, 0)
        XCTAssertEqual(try searches(list("")), 0)
        XCTAssertEqual(try searches(list(".sticky(row.head)") + "; " + list("")), sticky)
    }

    func testAViewportWithoutHeadersIsDrawnInOrder() throws {
        let screen = try open(Self.list(""))
        let names = paint(screen, at: 100).map(\.name)
        XCTAssertFalse(names.contains("head-0"))
        XCTAssertEqual(names, names.sorted { Int($0.split(separator: "-")[1])! < Int($1.split(separator: "-")[1])! })
    }
}
