@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class LinearBarTests: XCTestCase {
    private let size = CGSize(width: 200, height: 40), tall = CGSize(width: 200, height: 80)
    private var events: [String] = []

    private func open(_ options: String, _ modifiers: String = "", state: String = "", trailing: String = "", rightToLeft: Bool = false) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile("""
        state at = 0.25
        state off = false
        state shown = true
        \(state)
        VStack(spacing: 0) {
            if shown {
                Slider(at, min: 0, max: 1, lineWidth: 4).linear(\(options)).frame(width: 200, height: 40).id("bar").disabled(off)\(modifiers)
                    .onChange { emit("change", newValue) }
            }
            \(trailing)
        }
        """), title: "", size: trailing.isEmpty ? size : tall, state: [:], rightToLeft: rightToLeft)
        screen.clock.uptime = { 1000 }
        events = []
        screen.emitted = { [unowned self] name, args in
            events.append(([name] + args.map { $0 == .null ? "nil" : $0.text }).joined(separator: " "))
            return true
        }
        draw(screen)
        return screen
    }

    private func draw(_ screen: Screen, at time: Double = 0, scale: Double = 1) { screen.frame(screen.initialSize, scale: scale, time: time) }

    private func bar(_ screen: Screen) throws -> LinearBar.Shown {
        var found: LinearBar.Shown?
        screen.change(0) { $0.root.forEachDescendant { if let shown = ($0.renderObject as? Look)?.bar?.shown { found = shown } } }
        return try XCTUnwrap(found)
    }

    private func press(_ screen: Screen, _ x: CGFloat) { screen.down(CGPoint(x: x, y: 20), button: 0, clicks: 1, modifiers: 0) }
    private func drag(_ screen: Screen, _ x: CGFloat) { screen.move(CGPoint(x: x, y: 20), held: true) }
    private func release(_ screen: Screen, _ x: CGFloat) { screen.up(CGPoint(x: x, y: 20), button: 0, clicks: 1, modifiers: 0) }

    func testTheBarShowsBufferedPartsAndThePreview() throws {
        let shown = try bar(open("[\"align\": \"center\", \"round\": true, \"fetching\": 0.5, \"ranges\": [[0.2, 0.8], [0.9, 1]], \"preview\": 0.6]"))
        XCTAssertEqual(shown.geometry.container, CGRect(x: 0, y: 18, width: 200, height: 4))
        XCTAssertEqual(shown.progress.width, 50)
        XCTAssertEqual(shown.geometry.fetching.width, 100)
        XCTAssertEqual(shown.geometry.ranges.map(\.minX), [40])
        XCTAssertEqual(shown.geometry.preview?.width, 120)
        XCTAssertNil(shown.wait)
    }

    func testPlaybackMovesTheBarBetweenUpdates() throws {
        let screen = try open("[:]", ".playback(clock)", state: "state clock = [\"duration\": 100, \"begin\": 990, \"offset\": 10, \"seek\": 1]")
        XCTAssertEqual(try bar(screen).progress.width, 40)
        XCTAssertEqual(try XCTUnwrap(bar(screen).wait), 0.5, accuracy: 1e-9)
        draw(screen, at: 30)
        XCTAssertEqual(try bar(screen).progress.width, 100)
        screen.show(["clock": ["duration": 100, "begin": 990, "offset": 10.1, "seek": 1]])
        draw(screen, at: 30)
        XCTAssertEqual(try bar(screen).progress.width, 100)
        screen.show(["clock": ["duration": 100, "begin": 1030, "offset": 20, "speed": 2, "seek": 2]])
        draw(screen, at: 40)
        XCTAssertEqual(try bar(screen).progress.width, 80)
        draw(screen, at: 40, scale: 2)
        XCTAssertEqual(try XCTUnwrap(bar(screen).wait), 0.125, accuracy: 1e-9)
        draw(screen, at: 500)
        XCTAssertEqual(try bar(screen).progress.width, 200)
        XCTAssertNil(try bar(screen).wait)
        screen.show(["clock": ["duration": 100, "offset": 25, "speed": 0]])
        draw(screen, at: 501)
        draw(screen, at: 600)
        XCTAssertEqual(try bar(screen).progress.width, 50)
        XCTAssertNil(try bar(screen).wait)
        screen.show(["clock": .null])
        draw(screen, at: 601)
        XCTAssertEqual(try bar(screen).progress.width, 50)
    }

    func testALiveBarReportsWhileDragging() throws {
        let screen = try open("[:]", ".onScrub { emit(\"scrub\", phase, value) }")
        press(screen, 100)
        drag(screen, 150)
        release(screen, 50)
        XCTAssertEqual(events, ["scrub hover 0.5", "scrub start nil", "scrub hover 0.75", "change 0.75", "scrub end nil", "change 0.25", "scrub move nil"])
    }

    func testAnOfflineBarFollowsTheDragAndReportsOnRelease() throws {
        let screen = try open("[\"live\": false]", ".playback([\"duration\": 100, \"speed\": 0]).onScrub { emit(\"scrub\", phase, value) }")
        XCTAssertEqual(try bar(screen).progress.width, 0)
        press(screen, 100)
        draw(screen)
        XCTAssertEqual(try bar(screen).progress.width, 100)
        drag(screen, 150)
        draw(screen)
        XCTAssertEqual(try bar(screen).progress.width, 150)
        XCTAssertFalse(events.contains { $0.hasPrefix("change") })
        release(screen, 150)
        draw(screen)
        XCTAssertEqual(try bar(screen).progress.width, 0)
        XCTAssertEqual(events, ["scrub hover 0.5", "scrub start nil", "scrub move nil", "scrub hover 0.75", "scrub move 0.75", "scrub end nil", "change 0.75", "scrub move nil"])
        screen.exit()
        XCTAssertEqual(events.last, "scrub hover nil")
    }

    func testPaddingInsetsTheValueButNotTheWholeControlPreview() throws {
        let screen = try open("[\"live\": false, \"scrubUsesControlWidth\": true]", ".padding(h: 50).onScrub { emit(\"scrub\", phase, value) }")
        XCTAssertEqual(try bar(screen).geometry.container.width, 100)
        press(screen, 100)
        drag(screen, 125)
        release(screen, 125)
        XCTAssertEqual(events.filter { $0.hasPrefix("scrub hover") }, ["scrub hover 0.5", "scrub hover 0.625"])
        XCTAssertEqual(events.last { $0.hasPrefix("change") }, "change 0.75")
    }

    func testRightToLeftReadsThePointerFromTheRight() throws {
        let screen = try open("[:]", rightToLeft: true)
        XCTAssertEqual(try bar(screen).progress, CGRect(x: 0, y: 0, width: 50, height: 4))
        press(screen, 50)
        release(screen, 50)
        XCTAssertEqual(events, ["change 0.75"])
    }

    func testDisablingOrRemovingTheBarEndsTheDrag() throws {
        for (slot, value, end) in [("off", true, ["scrub end nil"]), ("shown", false, [])] as [(String, Bool, [String])] {
            let screen = try open("[\"live\": false]", ".onScrub { if phase != \"hover\" { emit(\"scrub\", phase, value) } }")
            press(screen, 100)
            events = []
            screen.show([slot: .bool(value)])
            draw(screen)
            drag(screen, 150)
            release(screen, 150)
            XCTAssertEqual(events, end, slot)
            screen.show([slot: .bool(!value)])
            draw(screen)
            XCTAssertEqual(try bar(screen).progress.width, 50, slot)
        }
    }

    func testADragWithoutAReleaseEndsWhenThePointerComesBack() throws {
        for options in ["[:]", "[\"live\": false]"] {
            let screen = try open(options, ".onScrub { if phase != \"hover\" { emit(\"scrub\", phase, value) } }", trailing: "Rect().fill(\"accent\").frame(width: 200, height: 40).onTap { emit(\"tap\") }")
            press(screen, 100)
            drag(screen, 150)
            screen.exit()
            events = []
            let below = CGPoint(x: 20, y: 60)
            screen.move(below, held: false)
            XCTAssertEqual(events, ["scrub end nil"], options)
            screen.down(below, button: 0, clicks: 1, modifiers: 0)
            screen.up(below, button: 0, clicks: 1, modifiers: 0)
            XCTAssertEqual(events, ["scrub end nil", "tap"], options)
            draw(screen)
            XCTAssertEqual(try bar(screen).progress.width, 50, options)
        }
    }

    func testAReleaseOutsideTheBarClearsTheHoverPreview() throws {
        let screen = try open("[\"live\": false]", ".onScrub { if phase == \"hover\" { emit(\"scrub\", phase, value) } }", trailing: "Rect().frame(width: 200, height: 40)")
        press(screen, 100)
        drag(screen, 150)
        screen.up(CGPoint(x: 150, y: 60), button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(events, ["scrub hover 0.5", "scrub hover 0.75", "change 0.75", "scrub hover nil"])
    }

    func testAPlayingBarOutsideTheViewportAsksForNoFrames() throws {
        let screen = try Screen(document: LoomCompiler.compile("""
        ScrollView {
            VStack(spacing: 0) {
                Rect().frame(width: 200, height: 60)
                Slider(0, min: 0, max: 1, lineWidth: 4).linear([:]).playback(["duration": 100]).frame(width: 200, height: 40)
                Rect().frame(width: 200, height: 200)
            }
        }.frame(width: 200, height: 40)
        """), title: "", size: size, state: [:])
        screen.clock.uptime = { 1000 }
        draw(screen)
        XCTAssertNil(try bar(screen).wait)
        for (offset, plays) in [(30, true), (120, false)] as [(CGFloat, Bool)] {
            screen.change(0) { $0.root.forEachDescendant { if $0.kind == .scroll { $0.scrollOffset.y = offset } }; if $0.root.kind == .scroll { $0.root.scrollOffset.y = offset } }
            draw(screen, at: 10)
            XCTAssertEqual(try bar(screen).wait != nil, plays, "\(offset)")
            XCTAssertEqual(try bar(screen).progress.width, 20)
        }
    }

    func testAPlainSliderKeepsItsKnob() throws {
        let screen = try Screen(document: LoomCompiler.compile("VStack { Slider(0.5, min: 0, max: 1).linear([:]).frame(width: 200, height: 40) }"), title: "", size: size, state: [:])
        draw(screen)
        var bars: [LinearBar?] = []
        screen.change(0) { $0.root.forEachDescendant { if $0.kind == .slider { bars.append(($0.renderObject as? Look)?.bar) } } }
        XCTAssertEqual(bars.count, 1)
        XCTAssertTrue(bars.allSatisfy { $0 == nil })
    }
}
