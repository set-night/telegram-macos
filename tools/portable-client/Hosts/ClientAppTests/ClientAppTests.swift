@testable import ClientApp
import ClientPlatform
import Foundation
import ImageDecodeIsolated
import LoomCompiler
import LoomCore
import PlatformServices
import Postbox
import SwiftSignalKit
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

    private func sample() throws -> ClientApp {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = SampleApp.logs
        let app = try ClientApp(ClientOptions(["--root", root.path, "--documents", Self.documents.path, "--sample"])), manager = app.session.manager
        addTeardownBlock {
            let opened = DispatchGroup()
            opened.enter()
            _ = manager.transaction { _ in }.start(completed: { opened.leave() })
            for box in [manager.mediaBox.storageBox, manager.mediaBox.cacheStorageBox] {
                opened.enter()
                _ = (box.totalSize() |> take(1)).start(completed: { opened.leave() })
            }
            _ = opened.wait(timeout: .now() + 10)
            try? FileManager.default.removeItem(at: root)
        }
        return app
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

    private func place(_ id: String, in column: Screen) -> CGPoint? {
        stride(from: 4, to: 640, by: 4).lazy.map { CGPoint(x: 150, y: $0) }.first { column.hit($0) { $0.style.id == id } != nil }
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
        click(try XCTUnwrap(place("find", in: settings)), window, at: 1)
        window.type("privacy")
        XCTAssertEqual(settings.value("text").asString, "privacy")
        XCTAssertEqual(window.value("draft").asString, "")
    }

    func testEscapeInTheSettingsSearchLeavesTheEditedMessageAlone() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        defer { Desktop.screen = nil }
        let settings = try embed("state query = \"\"\nVStack { TextField(\"Find\", text: $query).frame(height: 32).fillWidth().id(\"find\") }.padding(top: 60)", "settings", app)
        let quote: Value = ["title": "Edit Message", "text": "Hi", "icon": ""]
        app.show(Self.chat.merging(["settings": true, "quote": quote, "draft": "changed"]) { $1 })
        window.frame(Self.size, scale: 1, time: 0)
        click(try XCTUnwrap(place("find", in: settings)), window, at: 1)
        window.type("priv")
        try press("escape", window, at: 2)
        window.frame(Self.size, scale: 1, time: 3)
        XCTAssertEqual(settings.value("query").asString, "")
        XCTAssertFalse(settings.editing)
        XCTAssertEqual(window.value("quote"), quote)
        window.type("!")
        XCTAssertEqual(window.value("draft").asString, "changed!")
    }

    func testTheSearchGetsTheFocusBackWhenTheChatTakesNoMessages() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        _ = try embed("Text(\"Result\")", "search", app)
        app.show(["stage": "main", "searching": true, "chat": ["title": "News", "status": "", "typing": "", "writable": false, "muted": false]])
        app.focus("draft")
        window.frame(Self.size, scale: 1, time: 0)
        click(CGPoint(x: 100, y: 400), window, at: 1)
        window.type("a")
        XCTAssertEqual(window.value("search").asString, "a")
    }

    func testLeavingTheSearchWithItsArrowLeavesItsField() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        for (hasChat, start) in [(true, 0.0), (false, 10)] {
            window.show(hasChat ? Self.chat : ["stage": "main", "chat": .null])
            window.frame(Self.size, scale: 1, time: start)
            XCTAssertTrue(window.focus(on: "search"))
            window.type("ada")
            window.frame(Self.size, scale: 1, time: start + 1)
            XCTAssertEqual(window.hit(CGPoint(x: 26, y: 25)) { $0.style.id == "search-close" }?.element.style.id, "search-close")
            click(CGPoint(x: 26, y: 25), window, at: start + 2)
            XCTAssertEqual(window.value("searching"), false)
            XCTAssertEqual(window.editing, hasChat)
            window.type("x")
            window.frame(Self.size, scale: 1, time: start + 3)
            XCTAssertEqual(window.value("search").asString, "")
            XCTAssertEqual(window.value("searching"), false)
            if hasChat { XCTAssertEqual(window.value("draft").asString, "x") }
        }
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
        let history = try embed("VStack { ScrollView { VStack { for i in range(100) { Rect().frame(width: 50, height: 40) } } }.fillWidth().fillHeight() }.fillWidth().fillHeight()", "history", app)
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

    private func choose(_ action: String, _ main: ClientMain, _ window: Screen, number: Int32 = 303) throws {
        let peer = try XCTUnwrap(main.history?.peerId), id = MessageId(peerId: peer, namespace: Namespaces.Message.Cloud, id: number)
        wait(window) { main.history?.message(id) != nil }
        let history = try XCTUnwrap(main.history)
        main.history(history, menu: try XCTUnwrap(history.message(id)), album: [id])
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
        again.settled()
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

    func testAButtonLeadsBackToTheNewestMessages() throws {
        let (app, window, main, chats) = try opened(), spot = CGPoint(x: 866, y: 556)
        func offered() -> Bool { window.hit(spot) { $0.style.id == "latest" } != nil }
        main.open(chats[0])
        let history = try XCTUnwrap(main.history)
        wait(window) { !history.isLoading && (history.screen.scroller?.maxScrollOffset ?? 0) > 0 }
        for _ in 0 ..< 5 { wait(window) { true } }
        let list = try XCTUnwrap(history.screen.scroller)
        XCTAssertFalse(offered())
        (list.scrollOffset.y, list.sticksToBottom) = (0, false)
        wait(window) { offered() }
        XCTAssertTrue(offered())
        click(spot, window, at: clock + 1)
        clock += 2
        wait(window) { !offered() }
        XCTAssertFalse(offered())
        XCTAssertEqual(list.scrollOffset.y, list.maxScrollOffset, accuracy: 1)
        (list.scrollOffset.y, list.sticksToBottom) = (0, false)
        wait(window) { offered() }
        _ = main.engine.messages.clearHistoryInteractively(peerId: chats[0], threadId: nil, type: .forLocalPeer).start()
        wait(window) { !offered() }
        XCTAssertFalse(offered())
        withExtendedLifetime(app) {}
    }

    func testTheMessageOfAJumpLightsUp() throws {
        let (app, window, main, chats) = try opened(), id = MessageId(peerId: chats[0], namespace: Namespaces.Message.Cloud, id: 303)
        main.open(chats[0], message: id)
        let screen = try XCTUnwrap(main.history?.screen)
        func marks() -> [Value] { screen.value("ix").fields?.map(\.value) ?? [] }
        wait(window) { !marks().isEmpty }
        XCTAssertEqual(marks().count, 1)
        XCTAssertEqual(screen.value("ix").fields?.map(\.key).first, main.history?.message(id).map { String($0.stableId) })
        XCTAssertEqual(marks().first?.fields?["mh"]?.asString?.hasPrefix("palette.focusAnimationColor@"), true)
        wait(window) { marks().isEmpty }
        XCTAssertTrue(marks().isEmpty)
        XCTAssertEqual([0, 0.5, 1].map(ClientHistory.glow), [0, 0.32, 0])
        withExtendedLifetime(app) {}
    }

    private func center(_ name: String, in screen: Screen, line: UInt = #line) throws -> CGPoint {
        var found: Element?
        screen.root.forEachDescendant { if found == nil, Self.names($0).contains(where: { $0.contains(name) }) { found = $0 } }
        let element = try XCTUnwrap(found, name, line: line)
        var pose = Painter.pose(element), parent = element.parent
        while let outer = parent {
            if outer.kind.isScroll { pose = pose.then(.translation(-Double(outer.scrollOffset.x), -Double(outer.scrollOffset.y))) }
            if !outer.kind.isTransparent { pose = pose.then(Painter.pose(outer)) }
            parent = outer.parent
        }
        return pose.apply(CGPoint(x: element.frame.width / 2, y: element.frame.height / 2))
    }

    private static func names(_ element: Element) -> [String] {
        let texts = element.style.spans.asList?.compactMap { $0.fields?["text"]?.asString } ?? []
        return element.style.image.isEmpty ? texts : texts + [element.style.image]
    }

    private func image(_ message: Message?) -> String {
        (message?.media.first as? TelegramMediaImage).map { ClientMedia.prefix + "photo \($0.imageId.namespace) \($0.imageId.id)" } ?? ""
    }

    func testAnAlbumIsOneRowWithAMenuForEveryPart() throws {
        let (app, window, main, chats) = try opened()
        func id(_ number: Int32) -> MessageId { MessageId(peerId: chats[5], namespace: Namespaces.Message.Cloud, id: number) }
        main.open(chats[5], message: id(344))
        let history = try XCTUnwrap(main.history)
        wait(window) { !history.isLoading && history.screen.value("ix").fields?.isEmpty == false }
        let albums = history.rows.filter { $0.messages.count > 1 }
        XCTAssertEqual(albums.map(\.messages), [[id(342), id(343), id(344)], [id(345), id(346)], [id(347), id(348)]])
        XCTAssertEqual(history.screen.value("ix").fields?.map(\.key), [String(albums[0].key)])
        XCTAssertEqual(albums[1].files.count, 2)

        history.showLatest()
        for _ in 0 ..< 5 { wait(window) { true } }
        func pick(_ action: String, _ spot: CGPoint) throws {
            window.show(["menu": .null])
            wait(window) { window.value("menu") == .null }
            history.screen.down(spot, button: 1, clicks: 1, modifiers: 0)
            wait(window) { window.value("menu") != .null }
            let index = try XCTUnwrap(window.value("menu").asList?.firstIndex { $0.fields?["title"]?.asString == main.labels.text(action) }, action)
            _ = window.emitted?("menuPick", [.int(index)])
        }
        let left = image(history.message(id(347))), right = image(history.message(id(348)))
        XCTAssertLessThan(try center(left, in: history.screen).x, try center(right, in: history.screen).x)
        for (part, number) in [(right, 348), ("And the maps", 346), ("The list", 345), ("survey.zip", 346)] as [(String, Int32)] {
            try pick("Message.Context.Reply1", try center(part, in: history.screen))
            XCTAssertEqual(main.drafts[chats[5]]?.reply?.id, id(number))
            for _ in 0 ..< 5 { wait(window) { true } }
        }

        try pick("Message.Context.Forward", try center(right, in: history.screen))
        main.open(chats[4])
        XCTAssertEqual(main.drafts[chats[4]]?.forward, [id(348)])
        main.open(chats[5])
        let again = try XCTUnwrap(main.history)
        wait(window) { !again.isLoading && again.rows.count > 3 }
        for _ in 0 ..< 5 { wait(window) { true } }
        again.screen.down(CGPoint(x: 20, y: try center(right, in: again.screen).y), button: 1, clicks: 1, modifiers: 0)
        wait(window) { window.value("menu") != .null }
        let index = try XCTUnwrap(window.value("menu").asList?.firstIndex { $0.fields?["title"]?.asString == main.labels.text("Message.Context.Forward") })
        _ = window.emitted?("menuPick", [.int(index)])
        wait(window) { window.value("forwarding").asString?.isEmpty == false }
        XCTAssertEqual(window.value("forwarding").asString, "Forward 2 Messages")
        main.open(chats[4])
        XCTAssertEqual(main.drafts[chats[4]]?.forward, [id(347), id(348)])

        let other = try XCTUnwrap(main.history)
        wait(window) { !other.isLoading && other.count > 1 }
        var header = ClientChatHeader()
        (header.isSlow, header.attachable) = (true, true)
        main.history(other, header: header)
        window.frame(Self.size, scale: 1, time: clock + 1)
        _ = main.handle("send", ["with a comment"])
        wait(window) { window.value("dialog") != .null }
        XCTAssertEqual(window.value("dialog").fields?["text"]?.asString, main.labels.text("SlowMode.ForwardComment.Error"))
        app.show(["dialog": .null])
        main.history(other, header: header)
        window.frame(Self.size, scale: 1, time: clock + 2)
        _ = main.handle("send", [""])
        wait(window) { other.rows.last?.messages.count == 2 }
        XCTAssertEqual(other.rows.last?.messages.count, 2)
        withExtendedLifetime(app) {}
    }

    func testANarrowChatKeepsThePicturesInside() throws {
        let (app, window, main, chats) = try opened(), id = MessageId(peerId: chats[0], namespace: Namespaces.Message.Cloud, id: 307)
        main.open(chats[0], message: id)
        wait(window) { main.history?.message(id) != nil && main.history?.bubble.width ?? 0 > 0 }
        let history = try XCTUnwrap(main.history), message = try XCTUnwrap(history.message(id)), wide = history.bubble
        let narrow = ClientBubble(screen: wide.screen, labels: wide.labels, account: wide.account, width: 260, media: wide.media, avatars: wide.avatars)
        func photo(_ number: Int64, _ width: Int32, _ height: Int32, _ text: String) -> MessageHistoryEntry {
            let size = TelegramMediaImageRepresentation(dimensions: PixelDimensions(width: width, height: height), resource: LocalFileMediaResource(fileId: number), progressiveSizes: [], immediateThumbnailData: nil)
            let image = TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.LocalImage, id: number), representations: [size], immediateThumbnailData: nil, reference: nil, partialReference: nil, flags: [])
            return MessageHistoryEntry(message: message.withUpdatedText(text).withUpdatedMedia([image]), isRead: true, location: nil, monthLocation: nil, attributes: .init(authorIsContact: false))
        }
        func frames(_ bubble: ClientBubble, _ entries: MessageHistoryEntry...) -> [CGRect] { bubble.row(entries, previous: nil, next: nil).parts.map(\.frame) }
        XCTAssertEqual(frames(wide, photo(1, 1080, 2400, "Up")).map(\.size), [CGSize(width: 135, height: 300)])
        XCTAssertEqual(frames(wide, photo(1, 512, 512, "Up"), photo(2, 512, 512, "")).map(\.size), [CGSize(width: 148, height: 148), CGSize(width: 148, height: 148)])
        XCTAssertEqual(frames(narrow, photo(1, 1920, 1200, "Up")).map(\.size), [CGSize(width: 172, height: 108)])
        let three = frames(narrow, photo(1, 1920, 1200, "Up"), photo(2, 512, 512, ""), photo(3, 512, 512, ""))
        XCTAssertEqual(three.count, 3)
        XCTAssertTrue(three.allSatisfy { $0.minX >= 0 && $0.maxX <= 260 && !$0.isEmpty })
        XCTAssertLessThanOrEqual((three.map(\.maxX).max() ?? 0) - (three.map(\.minX).min() ?? 0), 172)
        withExtendedLifetime(app) {}
    }

    func testMarksTypedInTheFieldKeepTheFormattingOfAnEditedMessage() throws {
        let (app, window, main, chats) = try opened(), id = MessageId(peerId: chats[1], namespace: Namespaces.Message.Cloud, id: 204)
        main.open(chats[1])
        try choose("Message.Context.Edit", main, window, number: 204)
        wait(window) { window.focus(on: "draft") && window.value("draft").asString?.isEmpty == false }
        XCTAssertEqual(main.drafts[chats[1]]?.edit?.id, id)
        window.key("up", modifiers: 16)
        window.type("**")
        for _ in 0 ..< 4 { window.key("right", modifiers: 0) }
        window.type("**")
        let draft = try XCTUnwrap(main.drafts[chats[1]]), sent = draft.outgoing(draft.text), made = ClientMarkup(sent.text, sent.entities)
        XCTAssertEqual(made.text, "They do. Same line of code:\nlet radius = 14")
        XCTAssertEqual(made.entities, [MessageTextEntity(range: 0 ..< 4, type: .Bold), MessageTextEntity(range: 28 ..< 43, type: .Pre(language: "swift"))])
        withExtendedLifetime(app) {}
    }

    func testSentTextIsFormattedAndSplit() throws {
        let (app, window, main, chats) = try opened()
        main.open(chats[1])
        let history = try XCTUnwrap(main.history)
        wait(window) { !history.isLoading && history.count > 1 }
        window.frame(Self.size, scale: 1, time: clock + 1)
        _ = main.handle("send", ["**bold** text"])
        wait(window) { preview(main, chats[1]) == "bold text" }
        XCTAssertEqual(preview(main, chats[1]), "bold text")
        let count = history.count
        window.frame(Self.size, scale: 1, time: clock + 2)
        _ = main.handle("send", [.string(String(repeating: "word ", count: 1000))])
        wait(window) { history.count > count + 1 }
        XCTAssertEqual(history.count, count + 2)
        withExtendedLifetime(app) {}
    }

    func testAnEditThatIsTooLongStaysInTheField() throws {
        let (app, window, main, chats) = try opened(), long = Value.string(String(repeating: "word ", count: 900))
        main.open(chats[0])
        try choose("Message.Context.Edit", main, window)
        window.frame(Self.size, scale: 1, time: clock + 1)
        _ = main.handle("typing", [long])
        _ = main.handle("send", [long])
        wait(window) { window.value("dialog") != .null }
        XCTAssertEqual(window.value("dialog").fields?["text"]?.asString, main.labels.text("ChatSend.Failure.MessageTooLong"))
        XCTAssertEqual(main.drafts[chats[0]]?.edit?.text, long.asString)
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

    private func stored(_ id: PeerId, _ main: ClientMain, _ window: Screen) -> ClientDraft? {
        var found: ClientDraft?
        _ = (main.account.postbox.transaction { ClientDraft($0.getPeerChatInterfaceState(id)) } |> deliverOnMainQueue).start(next: { found = $0 })
        wait(window) { found != nil }
        return found
    }

    func testAnUntouchedDraftFromElsewhereStaysAsItIs() throws {
        let (app, window, main, chats) = try opened()
        let quote = EngineMessageReplyQuote(text: "lake", offset: 3, entities: [], media: nil)
        let reply = EngineMessageReplySubject(messageId: MessageId(peerId: chats[0], namespace: Namespaces.Message.Cloud, id: 90_000), quote: quote, innerSubject: nil)
        let draft = ClientDraft(text: "bold words", entities: [MessageTextEntity(range: 0 ..< 4, type: .Bold)], reply: reply), elsewhere = ClientDrafts(main.account, engine: main.engine)
        elsewhere.write(chats[0], draft)
        wait(window) { !elsewhere.isWriting }
        main.open(chats[0])
        wait(window) { window.value("draft").asString == "bold words" }
        main.open(chats[1])
        main.finish()
        XCTAssertEqual(stored(chats[0], main, window), draft)

        main.open(chats[0])
        wait(window) { window.focus(on: "draft") }
        window.type("!")
        main.finish()
        XCTAssertEqual(stored(chats[0], main, window), ClientDraft(text: "bold words!", entities: draft.entities, reply: reply))
        withExtendedLifetime(app) {}
    }

    func testOnlyRealTextOfTheOpenChatBecomesADraft() throws {
        let (app, window, main, chats) = try opened()
        main.open(chats[0])
        wait(window) { window.focus(on: "draft") }
        window.type("  ")
        main.open(chats[1])
        main.finish()
        XCTAssertEqual(stored(chats[0], main, window), ClientDraft())
        main.open(chats[0])
        wait(window) { window.focus(on: "draft") }
        window.type("for one")
        main.open(chats[1])
        window.type("x")
        main.finish()
        XCTAssertEqual(stored(chats[0], main, window), ClientDraft(text: "  for one"))
        XCTAssertEqual(stored(chats[1], main, window), ClientDraft())
        withExtendedLifetime(app) {}
    }

    func testSettingsSearchFindsAndOpensPages() throws {
        let (app, window, main, _) = try opened()
        _ = main.handle("settings", [])
        wait(window) { app.screens["settings"]?.value("data").fields?["ready"]?.isTruthy == true }
        let settings = try XCTUnwrap(app.screens["settings"])
        func results() -> [String] { settings.value("results").fields?["items"]?.asList?.compactMap { $0.fields?["title"]?.fields?["key"]?.asString } ?? [] }
        let field = try XCTUnwrap(place("search", in: settings))
        window.down(field, button: 0, clicks: 1, modifiers: 0)
        window.up(field, button: 0, clicks: 1, modifiers: 0)
        wait(window) { settings.editing }
        window.type("p")
        wait(window) { !results().isEmpty }
        let several = results().count
        XCTAssertTrue(results().contains("AccountSettings.Proxy"))
        window.type("riv")
        wait(window) { results().count < several }
        XCTAssertFalse(results().contains("AccountSettings.Proxy"))
        window.key("a", modifiers: 16)
        window.type("blócked us")
        wait(window) { results().count == 1 }
        XCTAssertEqual(results(), ["PrivacySettings.BlockedUsers"])
        let id = try XCTUnwrap(settings.value("results").fields?["items"]?.asList?.first?.fields?["id"]?.asString), row = try XCTUnwrap(place(id, in: settings))
        window.down(row, button: 0, clicks: 1, modifiers: 0)
        for _ in 0 ..< 10 { wait(window) { true } }
        window.up(row, button: 0, clicks: 1, modifiers: 0)
        wait(window) { window.value("page") != .null }
        XCTAssertEqual(window.value("page").fields?["title"]?.asString, main.labels.text("PrivacySettings.BlockedUsers"))
        click(CGPoint(x: 150, y: 560), window, at: clock + 1)
        XCTAssertEqual(window.value("page").fields?["title"]?.asString, main.labels.text("PrivacySettings.BlockedUsers"))
        XCTAssertTrue(settings.editing)
        click(CGPoint(x: 600, y: 500), window, at: clock + 2)
        XCTAssertFalse(settings.editing)
        settings.show(["searching": true, "query": ""])
        wait(window) { settings.value("results").fields?["recentIds"]?.asList?.isEmpty == false }
        XCTAssertEqual(settings.value("results").fields?["recentIds"]?.asList?.count, 1)
        for (query, key, title) in [("two-step", "PrivacySettings.TwoStepVerification", "PrivacySettings.TwoStepVerification"), ("group chats", "NotificationSettings.GroupChats", "NotificationSettings.GroupChats")] {
            click(field, window, at: clock + 1)
            window.key("a", modifiers: 16)
            window.type(query)
            wait(window) { results().first == key }
            XCTAssertEqual(results().first, key)
            let id = try XCTUnwrap(settings.value("results").fields?["items"]?.asList?.first?.fields?["id"]?.asString)
            click(try XCTUnwrap(place(id, in: settings)), window, at: clock + 1)
            wait(window) { window.value("page").fields?["title"]?.asString == main.labels.text(title) }
            XCTAssertEqual(window.value("page").fields?["title"]?.asString, main.labels.text(title))
        }
        click(field, window, at: clock + 1)
        window.key("a", modifiers: 16)
        window.type("add account")
        wait(window) { results().contains("EditAccount.AddAccount") }
        XCTAssertTrue(results().contains("EditAccount.AddAccount"))
        window.key("a", modifiers: 16)
        window.type("storage")
        wait(window) { results().isEmpty }
        XCTAssertEqual(results(), [])
    }

    func testWordsForTheSettingsSearch() {
        XCTAssertEqual(ClientSettingsSearch.words("Two-Step  Vérification 2").map { String(decoding: $0.asList?.compactMap { $0.asInt.map(UInt16.init) } ?? [], as: UTF16.self) }, ["two", "step", "verification", "2"])
        XCTAssertEqual(ClientSettingsSearch.words(" - "), [])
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

    #if os(Windows)
    func testTimesFollowTheSystemClock() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["TZ"] != nil)
        ClientLabels.useSystemTimeZone()
        var now = time_t(Date().timeIntervalSince1970), local = tm()
        _localtime64_s(&local, &now)
        let date = Date(timeIntervalSince1970: TimeInterval(now)), formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        XCTAssertEqual(formatter.string(from: date), String(format: "%02d:%02d", local.tm_hour, local.tm_min))
        XCTAssertEqual(Calendar.current.component(.hour, from: date), Int(local.tm_hour))
        XCTAssertEqual(TimeZone.current.secondsFromGMT(for: date), NSTimeZone.default.secondsFromGMT(for: date))
        XCTAssertNil(ProcessInfo.processInfo.environment["TZ"])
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
