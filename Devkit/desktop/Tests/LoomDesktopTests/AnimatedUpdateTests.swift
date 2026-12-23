@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class AnimatedUpdateTests: XCTestCase {
    private struct Drawn {
        let frame: CGRect
        let alpha: Double
    }

    private final class Probe {
        let screen: Screen
        var size = CGSize(width: 300, height: 200)
        private(set) var drawn: [String: Drawn] = [:]
        private(set) var events: [String] = []

        init(_ source: String, _ state: [String: Value] = [:]) throws {
            screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: state)
            screen.draw { [weak self] name, canvas, rect in
                self?.drawn[name] = Drawn(frame: canvas.t.bounds(rect), alpha: canvas.alpha)
                return true
            }
            screen.emitted = { [weak self] name, _ in
                self?.events.append(name)
                return true
            }
            paint(0)
        }

        func paint(_ time: Double) {
            drawn = [:]
            screen.frame(size, scale: 1, time: time)
        }

        func run(_ action: String, _ arguments: [Value] = []) { XCTAssertTrue(screen.runtime.handle(action, arguments)) }

        func scroll(to offset: CGFloat) { screen.change(0) { $0.root.scrollOffset.y = offset } }

        func tops(_ time: Double) -> [String: Double] {
            paint(time)
            return drawn.mapValues { Double($0.frame.minY) }
        }
    }

    private static let half = LoomTimingCurve(.named("easeOut")).value(at: 0.5)

    private static func rows(_ actions: String, meta: String = "") -> String {
        """
        \(meta)
        state items = []
        ScrollView {
            List(spacing: 0) {
                for item in items key item { ZStack { Image("row-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: 40) }
            }
        }.fillWidth().fillHeight()
        \(actions)
        """
    }

    private static func items(_ range: Range<Int>) -> [String: Value] { ["items": .list(range.map { .int($0) })] }

    private func assertRect(_ rect: CGRect?, _ x: Double, _ y: Double, _ width: Double, _ height: Double, line: UInt = #line) {
        guard let rect else { return XCTFail("nothing is drawn", line: line) }
        for (value, expected) in [(rect.minX, x), (rect.minY, y), (rect.width, width), (rect.height, height)] {
            XCTAssertEqual(Double(value), expected, accuracy: 1e-6, "\(rect)", line: line)
        }
    }

    func testAnAnimatedChangeMovesResizesAndFades() throws {
        let probe = try Probe("""
        state on = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: on ? 120 : 20, height: 20).opacity(on ? 1 : 0.5).margin(leading: on ? 100 : 0)
            Image("own").frame(width: 20, height: 20).margin(top: on ? 100 : 40).animation(duration: 2, curve: "linear")
        }.fillWidth().fillHeight()
        on go() { withAnimation(1) { on = true } }
        on jump() { on = false }
        """)
        probe.run("go")
        probe.paint(1)
        assertRect(probe.drawn["a"]?.frame, 0, 0, 20, 20)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5, accuracy: 1e-6)
        probe.paint(1.5)
        assertRect(probe.drawn["a"]?.frame, 100 * Self.half, 0, 20 + 100 * Self.half, 20)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5 + 0.5 * Self.half, accuracy: 1e-6)
        assertRect(probe.drawn["own"]?.frame, 0, 55, 20, 20)
        probe.paint(2)
        assertRect(probe.drawn["a"]?.frame, 100, 0, 120, 20)
        assertRect(probe.drawn["own"]?.frame, 0, 70, 20, 20)
        probe.run("jump")
        probe.paint(4)
        assertRect(probe.drawn["a"]?.frame, 0, 0, 20, 20)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5, accuracy: 1e-6)
    }

    func testAnAnimatedChangeRecolors() throws {
        let probe = try Probe("""
        state on = false
        ZStack { Rect().fill(on ? "#ff0000" : "#0000ff").frame(width: 20, height: 20).id("box") }.fillWidth().fillHeight()
        on go() { withAnimation(1) { on = true } }
        """)
        var box: Element?
        probe.screen.runtime.root.forEachDescendant { if $0.style.id == "box" { box = $0 } }
        let element = try XCTUnwrap(box)
        probe.run("go")
        probe.paint(1)
        XCTAssertEqual(try XCTUnwrap(probe.screen.painter.animated(element)?.fill.ink).b, 1, accuracy: 0.01)
        probe.paint(1.5)
        let middle = try XCTUnwrap(probe.screen.painter.animated(element)?.fill.ink)
        XCTAssertGreaterThan(middle.r, 0.1)
        XCTAssertGreaterThan(middle.b, 0.1)
        probe.paint(2.1)
        XCTAssertNil(probe.screen.painter.animated(element))
    }

    func testANewUpdateContinuesFromWhatIsDrawn() throws {
        let probe = try Probe("""
        state x = 0
        ZStack(alignment: .topLeading) { Image("a").frame(width: 20, height: 20).margin(leading: x) }.fillWidth().fillHeight()
        on go(to) { withAnimation(1) { x = to } }
        """)
        probe.run("go", [.int(100)])
        probe.paint(1)
        probe.paint(1.5)
        let middle = try XCTUnwrap(probe.drawn["a"]).frame.minX
        XCTAssertEqual(Double(middle), 100 * Self.half, accuracy: 1e-6)
        probe.run("go", [.int(0)])
        probe.paint(1.5)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, middle, accuracy: 1e-6)
        probe.paint(2)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, middle * CGFloat(1 - Self.half), accuracy: 1e-6)
        probe.paint(2.6)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, 0)
    }

    func testRowsSlideWhenOneIsAdded() throws {
        for (meta, change) in [("", "withAnimation(1) { items = [9] + items }"), ("meta structuralAnimation = 1", "items = [9] + items")] {
            let probe = try Probe(Self.rows("on add() { \(change) }", meta: meta), Self.items(0..<4))
            probe.run("add")
            XCTAssertEqual(probe.tops(1), ["row-9": 0, "row-0": 0, "row-1": 40, "row-2": 80, "row-3": 120], meta)
            let middle = probe.tops(1.5)
            for row in 0..<4 { XCTAssertEqual(try XCTUnwrap(middle["row-\(row)"]), Double(row) * 40 + 40 * Self.half, accuracy: 1e-6, meta) }
            XCTAssertEqual(probe.tops(2.1), ["row-9": 0, "row-0": 40, "row-1": 80, "row-2": 120, "row-3": 160], meta)
        }
    }

    func testStructuralAnimationLeavesOtherChangesAlone() throws {
        let probe = try Probe("""
        meta structuralAnimation = 1
        state on = false
        state more = false
        VStack(spacing: 0, alignment: .leading) {
            if more { Rect().frame(width: 10, height: 50) }
            Image("a").frame(width: 20, height: 20).opacity(on ? 1 : 0.5).margin(leading: on ? 100 : 0)
            Spacer()
        }.fillWidth().fillHeight()
        on go() { on = true }
        on both() { more = true; on = false }
        """)
        probe.run("go")
        probe.paint(1)
        assertRect(probe.drawn["a"]?.frame, 100, 0, 20, 20)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 1)
        probe.run("both")
        probe.paint(2)
        assertRect(probe.drawn["a"]?.frame, 100, 0, 20, 20)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5)
        probe.paint(3.1)
        assertRect(probe.drawn["a"]?.frame, 0, 50, 20, 20)
    }

    func testVisibleRowsStayWhenRowsAboveThemChange() throws {
        let probe = try Probe(Self.rows("on add() { withAnimation(1) { items = [901, 902] + items } }"), Self.items(0..<40))
        probe.scroll(to: 410)
        let before = probe.tops(0.5)
        probe.run("add")
        for time in [1, 1.3, 1.6, 2.1] {
            let shown = probe.tops(time)
            for row in 10..<15 { XCTAssertEqual(try XCTUnwrap(shown["row-\(row)"]), try XCTUnwrap(before["row-\(row)"]), accuracy: 0.5, "\(row) \(time)") }
        }
    }

    func testRowsSlideFromTheirPlaceOnScreenWhenTheEndMovesUp() throws {
        let probe = try Probe(Self.rows("on cut() { withAnimation(1) { items = slice(items, 0, 18) } }"), Self.items(0..<20))
        probe.scroll(to: 600)
        XCTAssertEqual(probe.tops(0.5)["row-16"], 40)
        probe.run("cut")
        XCTAssertEqual(try XCTUnwrap(probe.tops(1)["row-16"]), 40, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(probe.tops(1.5)["row-16"]), 40 + 80 * Self.half, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(probe.tops(2.1)["row-16"]), 120, accuracy: 1e-6)
    }

    func testAPinnedHeaderStaysWhenRowsUnderItChange() throws {
        let probe = try Probe("""
        state items = []
        ScrollView {
            List(spacing: 0) {
                for item in items key item {
                    if item % 100 == 0 { ZStack { Image("head-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: 30).sticky() }
                    else { ZStack { Image("row-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: 40) }
                }
            }
        }.fillWidth().fillHeight()
        on add() { withAnimation(1) { items = [0, 901, 902] + slice(items, 1, 99) } }
        """, Self.items(0..<40))
        probe.scroll(to: 200)
        let before = probe.tops(0.5)
        XCTAssertEqual(before["head-0"], 0)
        probe.run("add")
        for time in [1, 1.5, 2.1] {
            let shown = probe.tops(time)
            XCTAssertEqual(try XCTUnwrap(shown["head-0"]), 0, accuracy: 1e-6, "\(time)")
            XCTAssertEqual(try XCTUnwrap(shown["row-6"]), try XCTUnwrap(before["row-6"]), accuracy: 1e-6, "\(time)")
        }
    }

    func testClicksUseTheFinalPlaceAtOnce() throws {
        let probe = try Probe("""
        state on = false
        ZStack(alignment: .topLeading) { Image("a").frame(width: 20, height: 20).onTap { emit("hit") }.margin(leading: on ? 100 : 0) }.fillWidth().fillHeight()
        on go() { withAnimation(1) { on = true } }
        """)
        probe.run("go")
        probe.paint(1)
        for x in [10.0, 110] {
            probe.screen.down(CGPoint(x: x, y: 10), button: 0, clicks: 1, modifiers: 0)
            probe.screen.up(CGPoint(x: x, y: 10), button: 0, clicks: 1, modifiers: 0)
            XCTAssertEqual(probe.events.count, x == 110 ? 1 : 0)
        }
    }

    func testScrollingAndResizingMoveNothing() throws {
        let probe = try Probe(Self.rows("on add() { items = [900] + items }", meta: "meta structuralAnimation = 1"), Self.items(0..<200))
        for (step, offset) in [0, 1_000, 40, 6_000, 6_050].enumerated() {
            probe.scroll(to: CGFloat(offset))
            for (name, top) in probe.tops(Double(step) / 60) { XCTAssertEqual(top, Double((Int(name.dropFirst(4)) ?? 0) * 40 - offset), accuracy: 1e-6, name) }
        }
        probe.run("add")
        probe.size.height = 260
        probe.scroll(to: 0)
        for (name, top) in probe.tops(1) where name != "row-900" { XCTAssertEqual(top, Double((Int(name.dropFirst(4)) ?? 0) * 40 + 40), accuracy: 1e-6, name) }
    }

    func testFramesAreRequestedOnlyWhileSomethingMoves() throws {
        let document = try LoomCompiler.compile("""
        state on = false
        ZStack(alignment: .topLeading) { Rect().frame(width: 20, height: 20).margin(leading: on ? 100 : 0) }.fillWidth().fillHeight()
        """)
        let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
        let painter = Painter(type: type, images: images, document: document), session = LoomLayoutSession(document: document, measurer: type, visibleRowsOnly: true)
        session.updateMotion = painter.updates
        let size = CGSize(width: 300, height: 200)
        func wake(_ time: Double) -> Double? {
            let root = session.layout(in: size)
            painter.time = time
            return painter.paint(root, size: size, background: .clear)
        }
        XCTAssertNil(wake(0))
        session.runtime.set("on", .bool(true))
        XCTAssertNil(wake(1))
        session.runtime.set("on", .bool(false), animation: 0.5)
        XCTAssertEqual(wake(2), 1.0 / 60)
        XCTAssertEqual(wake(2.4), 1.0 / 60)
        XCTAssertNil(wake(2.6))
    }
}
