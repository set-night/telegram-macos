@testable import ClientApp
import ClientPlatform
import Foundation
import ImageDecodeIsolated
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

    private static let logs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private static let logging: Void = {
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        Logger.setSharedLogger(Logger(rootPath: logs.path, basePath: logs.path))
        Logger.shared.logToConsole = false
    }()

    override class func tearDown() { try? FileManager.default.removeItem(at: logs) }

    private func sample() throws -> ClientApp {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = Self.logging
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

    func testOnlyMarkedAnimationsTakeTheTextColor() {
        XCTAssertTrue(["lottie:menu_reply:menu", "lottie:menu_reply:menu:hot", "lottie:ton_logo:tint:loop"].allSatisfy(Painter.takesColor))
        XCTAssertFalse(["lottie:menu", "lottie:duck_empty", "lottie:menu_add:still", "gif:sample:menu"].contains(where: Painter.takesColor))
    }

    func testEditingAndReplyingStayVisibleWhenAChatIsOpenedAgain() throws {
        let app = try sample(), window = try XCTUnwrap(app.window)
        var time = 0.0
        func wait(_ ready: () -> Bool) {
            let end = Date().addingTimeInterval(30)
            repeat {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                client_main_queue_drain()
                time += 0.02
                window.frame(Self.size, scale: 1, time: time)
            } while !ready() && Date() < end
        }
        app.start()
        wait { app.main?.chats?.ids.count == 6 }
        let main = try XCTUnwrap(app.main), chats = try XCTUnwrap(main.chats).ids
        for (action, title) in [("Message.Context.Edit", "Chat.Input.Accessory.EditMessage"), ("Message.Context.Reply1", nil)] as [(String, String?)] {
            main.open(chats[0])
            let id = MessageId(peerId: chats[0], namespace: Namespaces.Message.Cloud, id: 303)
            wait { main.history?.message(id) != nil }
            let history = try XCTUnwrap(main.history), message = try XCTUnwrap(history.message(id))
            main.history(history, menu: message)
            wait { window.value("menu") != .null }
            let items = window.value("menu").asList ?? []
            let index = try XCTUnwrap(items.firstIndex { $0.fields?["title"]?.asString == main.labels.text(action) }, action)
            _ = window.emitted?("menuPick", [.int(index)])
            wait { window.value("quote") != .null }
            let shown = window.value("quote")
            if let title { XCTAssertEqual(shown.fields?["title"]?.asString, main.labels.text(title)) }
            main.open(chats[1])
            wait { window.value("quote") == .null }
            XCTAssertEqual(window.value("quote"), .null)
            main.open(chats[0])
            wait { main.history?.message(id) != nil }
            XCTAssertEqual(window.value("quote"), shown)
        }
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
