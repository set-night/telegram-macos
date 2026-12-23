import Cocoa
import InAppSettings
import InputDataUI
import LoomAppKit
import LoomTelegram
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import TelegramMedia
import TelegramTheme
import WebKit
import XCTest
@testable import LockdownMode
import LockdownDialogs
import InstantPageOld
import InstantPageRendering
@testable import InstantPageUI

private func settle(_ seconds: TimeInterval, until done: () -> Bool = { false }) {
    let end = Date().addingTimeInterval(seconds)
    while !done(), Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
}

private func document(_ id: String) throws -> Document {
    let bundle = try XCTUnwrap(Bundle(for: InstantPageStack.self).resourceURL.flatMap { root in
        [root, Bundle(for: HarnessTests.self).bundleURL.deletingLastPathComponent()].compactMap { Bundle(url: $0.appendingPathComponent("InstantPageHarness_InstantPageUI.bundle")) }.first
    })
    let url = try XCTUnwrap(bundle.url(forResource: id, withExtension: "loomb", subdirectory: "Loom"))
    return try Document(data: Data(contentsOf: url), limits: .bundled)
}

private func locksDown(_ preferences: WKWebpagePreferences?) -> Bool {
    if #available(macOS 13.0, *) { return preferences?.isLockdownModeEnabled == true }
    return false
}

final class HarnessTests: XCTestCase {
    private final class Log { var events: [String] = [] }
    private final class PageScreen: LoomScreenController {
        var name = ""
        weak var log: Log?
        private func note(_ event: String) { log?.events.append("\(name).\(event)") }
        override func viewWillAppear(_ animated: Bool) { note("willAppear"); super.viewWillAppear(animated) }
        override func viewDidAppear(_ animated: Bool) { note("didAppear"); super.viewDidAppear(animated) }
        override func viewWillDisappear(_ animated: Bool) { note("willDisappear"); super.viewWillDisappear(animated) }
        override func viewDidDisappear(_ animated: Bool) { note("didDisappear"); super.viewDidDisappear(animated) }
        override func didRemovedFromStack() { note("removed"); super.didRemovedFromStack() }
    }
    private final class Context: AccountContextProtocol { let account = Account(), engine = TelegramEngine() }

    private let log = Log()
    private var window: NSWindow?

    private func page(_ number: Int64) throws -> InstantPageStack.Page {
        let screen = PageScreen(document: try document("instantPage.article"))
        (screen.name, screen.log) = ("c\(number)", log)
        return .init(webPageId: MediaId(namespace: 0, id: number), values: ["title": .string("Window \(number)")], controller: screen)
    }

    private func reader(_ root: InstantPageStack.Page, inWindow: Bool = true) throws -> (InstantPageStack, LoomScreenController) {
        _ = NSApplication.shared
        let stack = InstantPageStack(root: root)
        let screen = LoomScreenController(document: try document("instantPage.instantView"), state: ["windowed": false, "width": 600, "height": 400])
        screen.media = stack.media
        screen.loadViewIfNeeded(NSRect(x: 0, y: 0, width: 600, height: 400))
        stack.pageSizeProvider = { [weak screen] in screen?.view.bounds.size ?? .zero }
        stack.attach(screen)
        window = NSWindow(contentRect: screen.view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window?.isReleasedWhenClosed = false
        if inWindow { window?.contentView?.addSubview(screen.view) }
        stack.viewWillAppear(false)
        stack.viewDidAppear()
        run(screen, 0.1)
        return (stack, screen)
    }

    private func run(_ screen: LoomScreenController, _ seconds: TimeInterval = 0.8) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { screen.loomView?.updateNow(); RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    }

    func testStackForwardAndBackWithTheRealDocument() throws {
        let root = try page(1)
        let (stack, screen) = try reader(root)
        XCTAssertEqual(log.events, ["c1.willAppear", "c1.didAppear"])
        XCTAssertTrue(root.controller.view.isDescendant(of: screen.view))
        for _ in 0 ..< 2 {
            log.events.removeAll()
            stack.push(try page(2))
            run(screen)
            XCTAssertEqual(stack.stack.map(\.webPageId.id), [1, 2])
            XCTAssertEqual(log.events, ["c1.willDisappear", "c2.willAppear", "c1.didDisappear", "c2.didAppear"])
            weak var left = stack.current?.controller
            log.events.removeAll()
            autoreleasepool { stack.back(); run(screen) }
            XCTAssertEqual(log.events, ["c2.removed", "c2.willDisappear", "c1.willAppear", "c2.didDisappear", "c1.didAppear"])
            XCTAssertNil(left)
            XCTAssertEqual(stack.stack.map(\.webPageId.id), [1])
        }
    }

    func testAReplacedQueuedPageIsReleased() throws {
        let (stack, screen) = try reader(try page(1))
        weak var dropped: LoomScreenController?
        try autoreleasepool {
            stack.push(try page(2)); run(screen, 0.15)
            let queued = try page(3)
            dropped = queued.controller
            stack.push(queued); run(screen, 0.05)
            stack.push(try page(4)); run(screen, 1.5)
        }
        XCTAssertEqual(stack.stack.map(\.webPageId.id), [1, 2, 4])
        XCTAssertNil(dropped)
    }

    func testDidAppearWaitsForAWindow() throws {
        let (stack, screen) = try reader(try page(1), inWindow: false)
        XCTAssertEqual(log.events, ["c1.willAppear"])
        window?.contentView?.addSubview(screen.view)
        screen.set("width", 601)
        run(screen, 0.1)
        XCTAssertEqual(log.events, ["c1.willAppear", "c1.didAppear"])
        XCTAssertEqual(stack.stack.count, 1)
    }

    func testArticleStateThemeGalleryAndAudio() throws {
        _ = NSApplication.shared
        let context = Context(), id = MediaId(namespace: 1, id: 5)
        let page = InstantPage(blocks: [], media: [:], isComplete: true, rtl: false, url: "", views: nil)
        let web = TelegramMediaWebpage(webpageId: id, content: .Loaded(.init(url: "https://example.com", title: "T", websiteName: "Site", instantPage: page)))
        let article = InstantPageArticle(context: context, url: "https://example.com", webPage: web, anchor: "deep")
        let appearance = ValuePromise<InstantViewAppearance>(.init(fontSerif: false, state: [id: IVReadState(blockId: 7, blockOffset: 12)]), ignoreRepeated: false)
        let details = try JSONDecoder().decode(InstantPageStoredState.self, from: Data(#"{"offset":0,"details":[{"index":2,"expanded":true,"details":[]},{"index":2,"expanded":false,"details":[]},{"index":3,"expanded":true,"details":[]}]}"#.utf8))
        let stored = Promise<InstantPageStoredState?>(details)
        article.session.binding = ("k", {}, appearance.get(), { _ in stored.get() }, { _ in .complete() })
        var documents: [LoomRecord] = []
        let stop = article.subscribe("articles.document", widths: .null) { if case let .record(record) = $0 { documents.append(record) } }
        settle(0.2)
        let read: Value = .record(["block": 7, "offset": 12.0])
        XCTAssertEqual(documents.last?["read"], read)
        XCTAssertEqual(documents.last?["storedDetails"], .record(["2": false, "3": true]))
        XCTAssertEqual(documents.last?["anchor"], "deep")
        XCTAssertEqual(documents.last?["dark"], false)
        appearance.set(.init(fontSerif: true, state: [id: IVReadState(blockId: 9, blockOffset: 1)]))
        stored.set(.single(nil))
        appearancePromise.set(TelegramPresentationTheme(.dark))
        settle(0.2)
        XCTAssertEqual(documents.last?["read"], read)
        XCTAssertEqual(documents.last?["storedDetails"], .record(["2": false, "3": true]))
        XCTAssertEqual(documents.last?["dark"], true)
        appearancePromise.set(TelegramPresentationTheme())
        settle(0.2)
        XCTAssertEqual(documents.last?["dark"], false)

        var galleries: [InteractionContentViewProtocol?] = []
        AppActions.register(.instantPageShowGallery) { galleries.append($1.2 as? InteractionContentViewProtocol) }
        article.session.openMedia(0)
        let screen = LoomScreenController(document: try document("instantPage.article"))
        article.attach(screen)
        article.session.openMedia(0)
        article.session.openMedia(4)
        XCTAssertEqual(galleries.map { $0 == nil }, [true, false])
        XCTAssertNil(galleries[1]?.contentInteractionView(for: 0, animateIn: false))

        let controller = APController()
        var playback: InstantPageAudioPlayback? = InstantPageAudioPlayback(context: context)
        InstantPageHooks.shared = InstantPageHooks(audioPlayer: { controller })
        var published: [Value] = []
        playback?.attach { published.append($0) }
        playback?.sync(items: ["a": InstantPageMedia(index: 1, media: TelegramMediaFile(2))])
        XCTAssertEqual(controller.listenerCount, 1)
        controller.finishQueue()
        XCTAssertEqual(published.count, 2)
        playback = nil
        XCTAssertEqual(controller.listenerCount, 0)
        stop()
    }

    func testTheOldAndTheNewEmbedFollowTheSameRules() throws {
        _ = NSApplication.shared
        let previous = Platform.current
        MacPlatform.install()
        defer { Platform.install(previous) }
        let suite = "Harness-\(UUID().uuidString)"
        LockdownMode.defaults = UserDefaults(suiteName: suite)!
        defer { LockdownMode.defaults.removePersistentDomain(forName: suite); LockdownMode.defaults = .standard }
        let html = """
            <a id='link' href='https://example.invalid/page'>x</a><iframe srcdoc="<script>TelegramWebviewProxy.postEvent('resize_frame', '{\\'height\\': 1}')</script>"></iframe>
            <script>TelegramWebviewProxy.postEvent('other', '{"height": 5}'); TelegramWebviewProxy.postEvent('resize_frame', '{"height": "7"}'); TelegramWebviewProxy.postEvent('resize_frame', '{"height": 120}');</script>
            """
        func trace(old: Bool, windowed: Bool, confirms: Bool) throws -> [String] {
            var heights: [Double] = [], asked: [String] = [], visited: Set<String> = []
            lockdownConfirmation = { _, url, answer in asked.append(url); answer(confirms) }
            let owner: AnyObject, web: WKWebView
            if old {
                let embed = OldWebEmbed(frame: .zero, url: nil, html: html, enableScrolling: true) { heights.append(Double($0)) }
                (owner, web) = (embed, embed.webView)
            } else {
                let control = try XCTUnwrap(InstantPageHostedEmbed(url: nil, html: html, enableScrolling: true).control { heights.append($0.asDouble ?? -1) })
                (owner, web) = (control, try XCTUnwrap(control.view as? WKWebView))
            }
            let window = Window(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            if windowed { window.contentView?.addSubview(web) }
            let observation = web.observe(\.url, options: [.new]) { view, _ in view.url.map { _ = visited.insert($0.absoluteString) } }
            settle(4) { !heights.isEmpty }
            settle(0.2)
            web.evaluateJavaScript("document.getElementById('link').click()")
            settle(1.5) { visited.contains { $0.contains("invalid") } }
            observation.invalidate()
            let preferences = web.configuration.defaultWebpagePreferences
            withExtendedLifetime(owner) {}
            return ["heights \(heights)", "asked \(asked)", "visited \(visited.filter { $0.contains("invalid") })", "persistent \(web.configuration.websiteDataStore.isPersistent)",
                    "lockdown \(locksDown(preferences))", "pool \(web.configuration.processPool === WKWebViewConfiguration.sharingAppLifetimeProcessPool().processPool)"]
        }
        for enabled in [false, true] {
            LockdownMode.isEnabled = enabled
            for (embeds, links, features) in [(LockdownMode.Rule.allow, LockdownMode.Rule.allow, LockdownMode.Rule.allow), (.allow, .ask, .never), (.allow, .never, .never), (.never, .allow, .never)] where enabled || links == .allow {
                LockdownMode.setRule(embeds, for: .webEmbeds)
                LockdownMode.setRule(links, for: .links)
                LockdownMode.setRule(features, for: .advancedWebFeatures)
                for windowed in [false, true] {
                    for confirms in [false, true] where confirms == false || links == .never {
                        let before = try trace(old: true, windowed: windowed, confirms: confirms), after = try trace(old: false, windowed: windowed, confirms: confirms)
                        print("EMBED enabled=\(enabled) embeds=\(embeds) links=\(links) windowed=\(windowed) confirms=\(confirms): \(after)")
                        XCTAssertEqual(before, after)
                    }
                }
            }
        }
    }
}
