@testable import LoomDesktop
import LoomCore
import XCTest

final class HostMenuTests: XCTestCase {
    private let size = CGSize(width: 400, height: 300)
    private var events: [String] = []
    private var folder = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "".write(to: folder.appendingPathComponent("prelude.loom"), atomically: true, encoding: .utf8)
        try """
        [{"name": "ui", "summary": "Host", "functions": [
          {"name": "menu", "summary": "Menu", "kind": "action", "access": "user", "parameters": ["event", "items", "hoverEvent", "options"], "parameterTypes": ["string", "[any]", "string", "record"], "optional": 2},
          {"name": "menu", "summary": "Menu", "kind": "async", "access": "user", "parameters": ["items"], "parameterTypes": ["[any]"], "returnType": "any"},
          {"name": "menuUpdate", "summary": "Update", "kind": "action", "access": "user", "parameters": ["items"], "parameterTypes": ["[any]"]}
        ]}]
        """.write(to: folder.appendingPathComponent("TelegramLibraries.json"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func open(_ source: String) throws -> Screen {
        let page = folder.appendingPathComponent(UUID().uuidString + ".loom")
        try ("import ui\n" + source).write(to: page, atomically: true, encoding: .utf8)
        let screen = try Screen(Options([page.path, "--prelude", folder.appendingPathComponent("prelude.loom").path]))
        screen.clock.uptime = { 0 }
        screen.emitted = { name, args in
            self.events.append(([name] + args.map(\.text)).joined(separator: " "))
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func page(_ items: String) -> String {
        """
        on picked(id) { emit("picked", id) }
        on opened() { emit("opened") }
        on closed() { emit("closed") }
        Rect().fillWidth().fillHeight().onMenu { ui.menu("picked", \(items), "", ["open": "opened", "close": "closed"]) }.onTap { emit("tap") }
        """
    }

    private let actions = """
    ["Reply", ["separator": true], ["title": "Info", "header": true], ["title": "Pin", "id": "pin", "enabled": false], ["title": "Mute", "id": "mute", "items": [["title": "Hour", "id": 60], ["title": "Day", "id": 1440]]], ["title": "Delete", "id": "delete", "destructive": true]]
    """

    private func click(_ screen: Screen, _ p: CGPoint, button: UInt32 = 0) {
        screen.move(p, held: false)
        screen.down(p, button: button, clicks: 1, modifiers: 0)
        screen.up(p, button: button, clicks: 1, modifiers: 0)
    }

    private func middle(_ screen: Screen, _ level: Int, _ row: Int) throws -> CGPoint {
        let frame = try XCTUnwrap(screen.hostMenu).levels[level].frame(of: row)
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func titles(_ screen: Screen, _ level: Int = 0) -> [String] { screen.hostMenu?.levels[level].entries.map(\.title) ?? [] }

    func testARightClickOpensTheMenuAndAPickRunsItsHandler() throws {
        let screen = try open(page(actions)), point = CGPoint(x: 40, y: 30)
        click(screen, point, button: 1)
        XCTAssertEqual(titles(screen), ["Reply", "", "Info", "Pin", "Mute", "Delete"])
        XCTAssertEqual(screen.hostMenu?.levels.first?.frame.origin, point)
        XCTAssertEqual(events, ["opened"])
        for row in [1, 2, 3] {
            click(screen, try middle(screen, 0, row))
            XCTAssertNotNil(screen.hostMenu)
        }
        click(screen, try middle(screen, 0, 5))
        XCTAssertNil(screen.hostMenu)
        click(screen, point, button: 1)
        click(screen, try middle(screen, 0, 0))
        XCTAssertEqual(events, ["opened", "picked delete", "closed", "opened", "picked 0", "closed"])
    }

    func testAClickOutsideOnlyClosesTheMenuAndARightClickMovesIt() throws {
        let screen = try open(page(actions))
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        click(screen, CGPoint(x: 380, y: 20))
        XCTAssertNil(screen.hostMenu)
        XCTAssertEqual(events, ["opened", "closed"])
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        click(screen, CGPoint(x: 220, y: 40), button: 1)
        XCTAssertEqual(screen.hostMenu?.levels.first?.frame.origin, CGPoint(x: 220, y: 40))
        XCTAssertEqual(events, ["opened", "closed", "opened", "closed", "opened"])
    }

    func testAClickThatClosesTheMenuOpensNoLink() throws {
        let screen = try open("""
        on picked(id) { emit("picked", id) }
        Text("[A long link that fills the line](https://example.com)").markdown().onLink { emit("link") }.onMenu { ui.menu("picked", ["One"]) }
        """)
        let point = CGPoint(x: 40, y: 8), beside = CGPoint(x: 38, y: 8)
        click(screen, point)
        XCTAssertEqual(events, ["link"])
        click(screen, point, button: 1)
        XCTAssertNotNil(screen.hostMenu)
        click(screen, beside)
        XCTAssertNil(screen.hostMenu)
        XCTAssertEqual(events, ["link"])
        click(screen, beside)
        XCTAssertEqual(events, ["link", "link"])
    }

    func testAnAwaitedMenuReturnsThePickOrNil() throws {
        let screen = try open("""
        Rect().fillWidth().fillHeight().onTap { let picked = await ui.menu([["title": "One", "id": "one"], "Two"]); emit("got", picked ?? "none") }
        """)
        click(screen, CGPoint(x: 40, y: 30))
        click(screen, try middle(screen, 0, 1))
        click(screen, CGPoint(x: 40, y: 30))
        XCTAssertTrue(screen.takes("escape", modifiers: 0))
        XCTAssertNil(screen.hostMenu)
        XCTAssertEqual(events, ["got 1", "got none"])
    }

    func testRestingOnARowOpensItsSubmenuAndLeavingClosesIt() throws {
        let screen = try open(page(actions))
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        screen.move(try middle(screen, 0, 4), held: false)
        screen.frame(size, scale: 1, time: 0.1)
        XCTAssertEqual(screen.hostMenu?.levels.count, 1)
        screen.frame(size, scale: 1, time: 0.2)
        XCTAssertEqual(titles(screen, 1), ["Hour", "Day"])
        let levels = try XCTUnwrap(screen.hostMenu).levels
        XCTAssertGreaterThan(levels[1].frame.midX, levels[0].frame.maxX)
        screen.move(try middle(screen, 0, 0), held: false)
        screen.move(try middle(screen, 1, 1), held: false)
        screen.frame(size, scale: 1, time: 0.5)
        XCTAssertEqual(screen.hostMenu?.levels.count, 2)
        screen.move(try middle(screen, 0, 0), held: false)
        screen.frame(size, scale: 1, time: 0.7)
        XCTAssertEqual(screen.hostMenu?.levels.count, 1)
        click(screen, try middle(screen, 0, 4))
        click(screen, try middle(screen, 1, 1))
        XCTAssertEqual(events, ["opened", "picked 1440", "closed"])
    }

    func testTheKeyboardWalksTheMenuAndItsSubmenu() throws {
        let screen = try open(page(actions))
        func press(_ keys: String...) { for key in keys { XCTAssertTrue(screen.takes(key, modifiers: 0)) } }
        func selected() -> [Int?] { screen.hostMenu?.levels.map(\.selected) ?? [] }
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        press("down")
        XCTAssertEqual(selected(), [0])
        press("down")
        XCTAssertEqual(selected(), [4])
        press("right")
        XCTAssertEqual(selected(), [4, 0])
        press("left")
        XCTAssertEqual(selected(), [4])
        press("up", "up")
        XCTAssertEqual(selected(), [5])
        press("home", "down", "enter", "down", "enter")
        XCTAssertEqual(events, ["opened", "picked 1440", "closed"])
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        press("end", "up", "right", "escape")
        XCTAssertEqual(selected(), [4])
        press("escape")
        XCTAssertNil(screen.hostMenu)
        XCTAssertEqual(events.suffix(2), ["opened", "closed"])
    }

    func testTheMenuStaysInsideTheWindowAndScrolls() throws {
        let screen = try open(page("map(range(40), i => \"Row \" + str(i))"))
        click(screen, CGPoint(x: 390, y: 290), button: 1)
        let level = try XCTUnwrap(screen.hostMenu?.levels.first)
        XCTAssertTrue(CGRect(origin: .zero, size: size).contains(level.frame))
        XCTAssertTrue(screen.takes("up", modifiers: 0))
        let last = try XCTUnwrap(screen.hostMenu?.levels.first)
        XCTAssertEqual(last.selected, 39)
        XCTAssertLessThanOrEqual(last.frame(of: 39).maxY, last.frame.maxY)
        screen.scroll(CGPoint(x: level.frame.midX, y: level.frame.midY), dx: 0, dy: 10000, precise: false)
        click(screen, try middle(screen, 0, 1))
        XCTAssertEqual(events, ["opened", "picked 1", "closed"])
        click(screen, CGPoint(x: 40, y: 30), button: 1)
        screen.frame(CGSize(width: 300, height: 200), scale: 1, time: 1)
        XCTAssertNil(screen.hostMenu)
    }

    func testAPressCanDragToAnItem() throws {
        let screen = try open("""
        on picked(id) { emit("picked", id) }
        Rect().fillWidth().fillHeight().tapOnPress().onTap { ui.menu("picked", ["One", "Two"]) }
        """)
        screen.down(CGPoint(x: 40, y: 30), button: 0, clicks: 1, modifiers: 0)
        let row = try middle(screen, 0, 1)
        screen.move(row, held: true)
        screen.up(row, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(events, ["picked 1"])
        XCTAssertNil(screen.hostMenu)
    }

    func testAnUpdateKeepsTheMenuAndTheSelectedRow() throws {
        let screen = try open("""
        on picked(id) { emit("picked", id) }
        on more() { ui.menuUpdate([["title": "New", "id": "new"], ["title": "Beta", "id": "b"], ["title": "Alpha", "id": "a"]]) }
        Rect().fillWidth().fillHeight().onTap { ui.menu("picked", [["title": "A", "id": "a"], ["title": "B", "id": "b"]]) }
        """)
        click(screen, CGPoint(x: 40, y: 30))
        XCTAssertTrue(screen.takes("down", modifiers: 0))
        screen.send("more")
        XCTAssertEqual(titles(screen), ["New", "Beta", "Alpha"])
        XCTAssertEqual(screen.hostMenu?.levels.first?.selected, 2)
        XCTAssertEqual(screen.hostMenu?.levels.first?.frame.origin, CGPoint(x: 40, y: 30))
        XCTAssertTrue(screen.takes("enter", modifiers: 0))
        XCTAssertEqual(events, ["picked a"])
    }

    func testAFocusedControlOpensTheMenuAtItsCenter() throws {
        let screen = try open("""
        on picked(id) { emit("picked", id) }
        ZStack(alignment: .topLeading) { Rect().frame(width: 60, height: 40).margin(leading: 20, top: 10).onTap { ui.menu("picked", ["One"]) } }
        """)
        screen.key("tab", modifiers: 0)
        XCTAssertTrue(screen.takes("space", modifiers: 0))
        XCTAssertEqual(screen.hostMenu?.levels.first?.frame.origin, CGPoint(x: 50, y: 30))
        XCTAssertTrue(screen.takes("down", modifiers: 0))
        XCTAssertTrue(screen.takes("enter", modifiers: 0))
        XCTAssertEqual(events, ["picked 0"])
    }

    func testAnEmbeddedScreenShowsItsMenuOverTheWholeWindow() throws {
        let child = try open("""
        on picked(id) { emit("picked", id) }
        Rect().fillWidth().fillHeight().onMenu { ui.menu("picked", ["One", "Two", "Three"]) }
        """)
        let window = try open("ZStack(alignment: .topLeading) { Media(\"screen:child\").frame(width: 80, height: 40).margin(leading: 100, top: 50) }")
        window.embedded = { $0 == "screen:child" ? child : nil }
        window.frame(size, scale: 1, time: 0)
        click(window, CGPoint(x: 120, y: 70), button: 1)
        XCTAssertNil(child.hostMenu)
        XCTAssertEqual(window.hostMenu?.levels.first?.frame.origin, CGPoint(x: 120, y: 70))
        click(window, try middle(window, 0, 2))
        XCTAssertEqual(events, ["picked 2"])
    }
}
