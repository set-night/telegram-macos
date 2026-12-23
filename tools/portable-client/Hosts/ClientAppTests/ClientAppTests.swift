@testable import ClientApp
import ClientPlatform
import Foundation
import ImageDecodeIsolated
import LoomCompiler
import LoomCore
import PlatformServices
import Postbox
import TelegramCore
import XCTest

#if os(Windows)
import ucrt
private func duplicate(_ descriptor: Int32) -> Int32 { _dup(descriptor) }
private func restore(_ source: Int32, _ target: Int32) { _ = _dup2(source, target) }
private func shut(_ descriptor: Int32) { _ = _close(descriptor) }
#else
private func duplicate(_ descriptor: Int32) -> Int32 { dup(descriptor) }
private func restore(_ source: Int32, _ target: Int32) { _ = dup2(source, target) }
private func shut(_ descriptor: Int32) { _ = close(descriptor) }
#endif

final class ClientAppTests: XCTestCase {
    private func labels() throws -> ClientLabels {
        let strings = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../app/assets/Localizable.strings").standardized
        return ClientLabels(try Environment(strings), account: PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(1)))
    }

    private func withoutErrorOutput(_ body: () -> Void) {
        fflush(nil)
        let kept = duplicate(2)
        shut(2)
        body()
        restore(kept, 2)
        shut(kept)
    }

    private static let documents = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../app/fixtures").standardized

    private static let logs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private static let logging: Void = {
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        Logger.setSharedLogger(Logger(rootPath: logs.path, basePath: logs.path))
        Logger.shared.logToConsole = false
    }()

    override class func tearDown() { try? FileManager.default.removeItem(at: logs) }

    private func sample() throws -> ClientApp {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        _ = Self.logging
        return try ClientApp(ClientOptions(["--root", root.path, "--documents", Self.documents.path, "--sample"]))
    }

    func testEveryDocumentAfterSignInOpens() throws {
        let app = try sample(), files = try FileManager.default.contentsOfDirectory(atPath: Self.documents.path).filter { $0.hasSuffix(".loom") }
        let imported = try files.reduce(into: Set<String>()) { found, file in
            let text = try String(contentsOf: Self.documents.appendingPathComponent(file), encoding: .utf8)
            for line in text.split(separator: "\n") where line.hasPrefix("import ") {
                let parts = line.split(separator: "\"")
                if parts.count > 1, parts[1].hasPrefix("./") { found.insert(String(parts[1].dropFirst(2))) }
            }
        }
        let opened = files.filter { !imported.contains($0) && !$0.hasPrefix("auth.") }.sorted()
        XCTAssertTrue(Set(["client.window.loom", "client.profile.loom", "chatlist.list.loom", "chat.history.list.drawn.loom", "settings.root.loom"]).isSubset(of: opened))
        for file in opened { XCTAssertNoThrow(try app.screen(String(file.dropLast(5)), libraries: { _ in }), file) }
    }

    private static let size = CGSize(width: 900, height: 640)

    private static let chat: [String: Value] = ["stage": "main", "chat": ["title": "Ada Park", "status": "", "typing": "", "writable": true, "muted": false]]

    func testShiftEnterStartsANewLineAndEnterSends() throws {
        let window = try sample().screen("client.window", state: Self.chat, libraries: { _ in })
        var sent: [String] = []
        window.emitted = { name, arguments in
            if name == "send" { sent.append(arguments.first?.asString ?? "") }
            return true
        }
        window.frame(Self.size, scale: 1, time: 0)
        XCTAssertTrue(window.focus(on: "draft"))
        window.type("one")
        window.key("enter", modifiers: 1)
        window.type("two")
        XCTAssertEqual(sent, [])
        XCTAssertEqual(window.value("draft").asString, "one\ntwo")
        window.frame(Self.size, scale: 1, time: 0.1)
        window.key("enter", modifiers: 0)
        XCTAssertEqual(sent, ["one\ntwo"])
        XCTAssertEqual(window.value("draft").asString, "")
    }

    private func press(_ name: String, _ window: Screen, at time: Double) throws {
        Desktop.screen = window
        key(0, UInt32(try XCTUnwrap(Screen.keys.firstIndex(of: name))), 0)
        window.frame(Self.size, scale: 1, time: time)
    }

    func testEscapeClosesTheTopmostThing() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        defer { Desktop.screen = nil }
        app.show(Self.chat.merging(["searching": true, "quote": ["title": "Ada Park", "text": "Hi", "icon": ""]]) { $1 })
        var answer = "", picked = false
        app.ask(ClientDialog(text: "Delete?")) { answer = $0 }
        app.choose([["id": "pin", "title": "Pin"]]) { _ in picked = true }
        window.frame(Self.size, scale: 1, time: 0)

        try press("escape", window, at: 1)
        XCTAssertEqual(answer, "cancel")
        XCTAssertEqual(window.value("dialog"), .null)
        XCTAssertNotEqual(window.value("menu"), .null)
        try press("escape", window, at: 2)
        XCTAssertEqual(window.value("menu"), .null)
        XCTAssertFalse(picked)
        XCTAssertTrue(window.value("searching").isTruthy)

        XCTAssertTrue(window.focus(on: "search"))
        window.type("ada")
        window.frame(Self.size, scale: 1, time: 3)
        try press("escape", window, at: 4)
        XCTAssertFalse(window.value("searching").isTruthy)
        XCTAssertEqual(window.value("search").asString, "")
        XCTAssertNotEqual(window.value("quote"), .null)
        window.type("lost")
        XCTAssertEqual(window.value("search").asString, "")
    }

    private func click(_ place: CGPoint, _ window: Screen, at time: Double, during: () -> Void = {}) {
        window.down(place, button: 0, clicks: 1, modifiers: 0)
        window.frame(Self.size, scale: 1, time: time)
        during()
        window.up(place, button: 0, clicks: 1, modifiers: 0)
        window.frame(Self.size, scale: 1, time: time + 0.1)
        window.frame(Self.size, scale: 1, time: time + 0.2)
    }

    private func embed(_ source: String, _ name: String, _ app: ClientApp) throws -> Screen {
        let screen = try Screen(document: try LoomCompiler.compile(source), title: "", size: Self.size, state: [:])
        app.place(screen, name)
        return screen
    }

    func testTypingGoesToTheMessageAfterAClickInTheChat() throws {
        let app = try sample(), window = try XCTUnwrap(app.window), place = CGPoint(x: 600, y: 300)
        app.show(Self.chat)
        window.frame(Self.size, scale: 1, time: 0)
        for time in [1.0, 2.0] {
            click(place, window, at: time)
            window.type("a")
        }
        XCTAssertEqual(window.value("draft").asString, "aa")
    }

    func testMenusAndDialogsKeepTheKeysFromTheMessage() throws {
        let app = try sample(), window = try XCTUnwrap(app.window), place = CGPoint(x: 600, y: 300)
        let handle = window.emitted
        var sent = 0
        window.emitted = { name, arguments in
            if name == "send" { sent += 1 }
            return handle?(name, arguments) ?? false
        }
        app.show(Self.chat)
        window.frame(Self.size, scale: 1, time: 0)
        window.type("half")
        for (time, cover) in [(1.0, { app.choose([["id": "pin", "title": "Pin"]]) { _ in } }), (2.0, { app.ask(ClientDialog(text: "Open?")) { _ in } })] {
            click(place, window, at: time, during: cover)
            XCTAssertFalse(window.editing)
            window.type("x")
            window.key("enter", modifiers: 0)
            window.frame(Self.size, scale: 1, time: time + 0.3)
            XCTAssertEqual(window.value("draft").asString, "half")
            _ = window.send("escape")
            window.frame(Self.size, scale: 1, time: time + 0.4)
            window.frame(Self.size, scale: 1, time: time + 0.5)
            XCTAssertTrue(window.editing)
        }
        XCTAssertEqual(sent, 0)
    }

    func testAFieldInsideAPageKeepsItsFocusWhileAChatIsOpen() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        let settings = try embed("state text = \"\"\nVStack { TextField(\"Find\", text: $text).frame(height: 32).fillWidth().id(\"find\") }.padding(top: 60)", "settings", app)
        app.show(Self.chat.merging(["settings": true]) { $1 })
        window.frame(Self.size, scale: 1, time: 0)
        click(CGPoint(x: 100, y: 76), window, at: 1)
        window.type("privacy")
        XCTAssertEqual(settings.value("text").asString, "privacy")
        XCTAssertEqual(window.value("draft").asString, "")
    }

    func testAClickInTheResultsKeepsTheSearchField() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        _ = try embed("Text(\"Result\")", "search", app)
        app.show(Self.chat.merging(["searching": true]) { $1 })
        window.frame(Self.size, scale: 1, time: 0)
        click(CGPoint(x: 100, y: 400), window, at: 1)
        window.type("a")
        XCTAssertEqual(window.value("search").asString, "a")
        click(CGPoint(x: 600, y: 300), window, at: 2)
        window.type("b")
        XCTAssertEqual(window.value("draft").asString, "b")
        XCTAssertTrue(window.focus(on: "search"))
        try press("escape", window, at: 3)
        window.frame(Self.size, scale: 1, time: 4)
        window.type("c")
        XCTAssertEqual(window.value("draft").asString, "bc")
    }

    func testPageKeysScrollTheChatWhileTheMessageHasTheFocus() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        defer { Desktop.screen = nil }
        let history = try embed("ScrollView { VStack { for i in range(100) { Rect().frame(width: 50, height: 40) } } }.fillWidth().fillHeight()", "history", app)
        app.show(Self.chat)
        window.frame(Self.size, scale: 1, time: 0)
        XCTAssertTrue(window.focus(on: "draft"))
        window.type("half")
        try press("pagedown", window, at: 1)
        let list = try XCTUnwrap(history.scroller)
        XCTAssertGreaterThan(list.scrollOffset.y, 0)
        try press("pageup", window, at: 2)
        XCTAssertEqual(list.scrollOffset.y, 0)
        XCTAssertTrue(window.editing)
        XCTAssertEqual(window.value("draft").asString, "half")
    }

    func testOnlyMarkedAnimationsTakeTheTextColor() {
        XCTAssertTrue(["lottie:menu_reply:menu", "lottie:menu_reply:menu:hot", "lottie:ton_logo:tint:loop"].allSatisfy(Painter.takesColor))
        XCTAssertFalse(["lottie:menu", "lottie:duck_empty", "lottie:menu_add:still", "gif:sample:menu"].contains(where: Painter.takesColor))
    }

    private func wait(_ window: Screen, _ ready: () -> Bool) {
        let end = Date().addingTimeInterval(30)
        repeat {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            client_main_queue_drain()
            clock += 0.02
            window.frame(Self.size, scale: 1, time: clock)
        } while !ready() && Date() < end
    }

    private var clock = 0.0

    private func opened() throws -> (ClientApp, Screen, ClientMain, [PeerId]) {
        let app = try sample(), window = try XCTUnwrap(app.window)
        app.start()
        wait(window) { app.main?.chats?.ids.count == 6 }
        let main = try XCTUnwrap(app.main)
        return (app, window, main, try XCTUnwrap(main.chats).ids)
    }

    private func choose(_ action: String, _ main: ClientMain, _ window: Screen) throws {
        let peer = try XCTUnwrap(main.history?.peerId), id = MessageId(peerId: peer, namespace: Namespaces.Message.Cloud, id: 303)
        wait(window) { main.history?.message(id) != nil }
        let history = try XCTUnwrap(main.history)
        main.history(history, menu: try XCTUnwrap(history.message(id)))
        wait(window) { window.value("menu") != .null }
        let index = try XCTUnwrap(window.value("menu").asList?.firstIndex { $0.fields?["title"]?.asString == main.labels.text(action) }, action)
        _ = window.emitted?("menuPick", [.int(index)])
        wait(window) { window.value("quote") != .null }
    }

    func testEditingAndReplyingStayVisibleWhenAChatIsOpenedAgain() throws {
        let (app, window, main, chats) = try opened()
        for (action, title) in [("Message.Context.Edit", "Chat.Input.Accessory.EditMessage"), ("Message.Context.Reply1", nil)] as [(String, String?)] {
            main.open(chats[0])
            try choose(action, main, window)
            let shown = window.value("quote")
            if let title { XCTAssertEqual(shown.fields?["title"]?.asString, main.labels.text(title)) }
            main.open(chats[1])
            wait(window) { window.value("quote") == .null }
            XCTAssertEqual(window.value("quote"), .null)
            main.open(chats[0])
            wait(window) { window.value("quote") != .null }
            XCTAssertEqual(window.value("quote"), shown)
        }
        withExtendedLifetime(app) {}
    }

    private func preview(_ main: ClientMain, _ id: PeerId) -> String {
        let rows = main.chats?.screen.value("rows").fields?["rest"]?.asList ?? []
        let row = rows.first { $0.fields?["peerId"]?.asString == String(id.toInt64()) }
        return row?.fields?["text"]?.asList?.compactMap { $0.fields?["text"]?.asString }.joined() ?? ""
    }

    func testUnsentTextIsKeptAndShownInTheList() throws {
        let (app, window, main, chats) = try opened()
        main.open(chats[0])
        try choose("Message.Context.Reply1", main, window)
        let quote = window.value("quote")
        XCTAssertTrue(window.focus(on: "draft"))
        window.type("I will bring\nthe maps")
        main.open(chats[1])
        wait(window) { preview(main, chats[0]).hasPrefix(main.labels.text("ChatList.Draft")) }
        XCTAssertEqual(preview(main, chats[0]), main.labels.text("ChatList.Draft") + " I will bring the maps")
        main.finish()

        let again = try ClientMain(app, account: main.account)
        again.open(chats[0])
        wait(window) { window.value("quote") != .null }
        XCTAssertEqual(window.value("draft").asString, "I will bring\nthe maps")
        XCTAssertEqual(window.value("quote"), quote)
        _ = again.handle("send", ["I will bring the maps"])
        again.open(chats[1])
        wait(window) { !preview(again, chats[0]).hasPrefix(again.labels.text("ChatList.Draft")) }
        XCTAssertEqual(preview(again, chats[0]), "I will bring the maps")
    }

    func testADraftFromElsewhereFillsOnlyAnUntouchedField() throws {
        let (app, window, main, chats) = try opened()
        let elsewhere = ClientDrafts(main.account, engine: main.engine)
        main.open(chats[0])
        elsewhere.write(chats[0], ClientDraft(text: "from the phone"))
        wait(window) { window.value("draft").asString == "from the phone" }
        XCTAssertEqual(window.value("draft").asString, "from the phone")
        XCTAssertTrue(window.focus(on: "draft"))
        window.type("!")
        elsewhere.write(chats[0], ClientDraft(text: "newer"))
        wait(window) { !elsewhere.isWriting }
        for _ in 0 ..< 5 { wait(window) { true } }
        XCTAssertEqual(window.value("draft").asString, "from the phone!")
        withExtendedLifetime(app) {}
    }

    func testEditingAMessageLeavesTheUnsentTextAlone() throws {
        let (app, window, main, chats) = try opened()
        main.open(chats[0])
        wait(window) { window.focus(on: "draft") }
        window.type("half")
        try choose("Message.Context.Edit", main, window)
        XCTAssertEqual(window.value("draft").asString, "The text comes from the real message database.")
        _ = main.handle("quoteClosed", [])
        wait(window) { window.value("quote") == .null }
        XCTAssertEqual(window.value("draft").asString, "half")
        withExtendedLifetime(app) {}
    }

    func testWarningSurvivesWithoutErrorOutput() {
        var recorded: [String] = []
        Log.record = { recorded.append($0) }
        defer { Log.record = nil }
        withoutErrorOutput { Log.warn("picture") }
        XCTAssertEqual(recorded, ["picture"])
    }

    func testPreparedOutputTakesWritesThatCannotFail() {
        withoutErrorOutput {
            client_output_prepare()
            FileHandle.standardError.write(Data("dropped\n".utf8))
        }
    }

    #if !os(macOS)
    func testTimerFiresFromTheMainQueueAlone() {
        var ticks = 0
        let timer = ClientTimer(0.01, repeats: true) { ticks += 1 }
        let end = Date().addingTimeInterval(5)
        while ticks < 3, Date() < end {
            Thread.sleep(forTimeInterval: 0.01)
            client_main_queue_drain()
        }
        XCTAssertGreaterThanOrEqual(ticks, 3)
        withExtendedLifetime(timer) {}
    }
    #endif

    func testOnlyPassingFailuresAreTriedAgain() {
        XCTAssertTrue([IsolatedServiceError.overloaded, .deadlineExceeded, .timeLimitExceeded, .connectionLost].allSatisfy(\.mayPass))
        XCTAssertFalse([IsolatedServiceError.unavailable, .invalidRequest, .invalidReply].contains(where: \.mayPass))
    }

    func testLengthTakesAnyNumber() throws {
        let labels = try labels()
        XCTAssertEqual(labels.length(65.4), "1:05")
        XCTAssertEqual([Double.nan, -.infinity, -5].map { labels.length($0) }, ["0:00", "0:00", "0:00"])
        XCTAssertEqual([Double.infinity, 1e300].map { labels.length($0) }, ["5999:59", "5999:59"])
    }

    func testEntitiesOutsideTheTextAreCut() {
        let text = "a👩‍👩‍👧b\n"
        for lower in 0 ... 14 {
            for upper in lower ... 15 {
                for type in [MessageTextEntityType.BlockQuote(isCollapsed: false), .Pre(language: nil), .Mention, .Url] {
                    let paragraphs = ClientParagraph.read(text, [MessageTextEntity(range: lower ..< upper, type: type), MessageTextEntity(range: 2 ..< 900, type: .Bold)], side: "incoming")
                    XCTAssertFalse(paragraphs.isEmpty)
                }
            }
        }
    }

    func testPeaksTakeAnyWaveform() {
        for count in 0 ... 20 { XCTAssertEqual(ClientItem.peaks(Data(repeating: 255, count: count)), Array(repeating: 31, count: count * 8 / 5)) }
    }
}
