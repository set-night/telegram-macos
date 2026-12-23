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
        private var recorded = 0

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
            let updates = screen.painter.updates, keep = updates.keep
            updates.keep = { [weak self] in
                self?.recorded += 1
                keep?($0)
            }
            paint(0)
        }

        func records(_ action: String, at time: Double) -> Int {
            recorded = 0
            run(action)
            paint(time)
            return recorded
        }

        var places: Int {
            func count(_ e: Element) -> Int { e.children.reduce(e.kind.isTransparent ? 0 : 1) { $0 + count($1) } }
            return count(screen.runtime.root)
        }

        func paint(_ time: Double) {
            drawn = [:]
            screen.frame(size, scale: 1, time: time)
        }

        func run(_ action: String, _ arguments: [Value] = []) { XCTAssertTrue(screen.runtime.handle(action, arguments)) }

        func scroll(to offset: CGFloat) { screen.change(0) { $0.root.scrollOffset.y = offset } }

        func element(_ id: String) throws -> Element {
            var found: Element?
            screen.runtime.root.forEachDescendant { if $0.style.id == id { found = $0 } }
            return try XCTUnwrap(found, id)
        }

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

    private static func update(_ change: String, _ animated: Bool) -> String { animated ? "withAnimation(1) { \(change) }" : change }

    private static func list(_ actions: String, _ animated: Bool) -> String {
        """
        \(animated ? "" : "meta structuralAnimation = 1")
        state items = []
        state tall = -1
        ScrollView {
            List(spacing: 0) {
                for item in items key item { ZStack { Image("row-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: item == tall ? 90 : 40) }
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

    func testAnAnswerToAChangeAnimatesEverything() throws {
        let probe = try Probe("""
        state on = false
        state shown = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: 20, height: 20).opacity(shown ? 1 : 0.5).margin(leading: shown ? 100 : 0)
                .onChange(of: on) { withAnimation(1) { shown = true } }
        }.fillWidth().fillHeight()
        on go() { on = true }
        """)
        probe.run("go")
        probe.paint(1)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, 0)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5, accuracy: 1e-6)
        probe.paint(1.5)
        XCTAssertEqual(Double(try XCTUnwrap(probe.drawn["a"]).frame.minX), 100 * Self.half, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5 + 0.5 * Self.half, accuracy: 1e-6)
    }

    func testPlacesAreRecordedOnlyForAnimatedUpdates() throws {
        let structural = try Probe("""
        meta structuralAnimation = 1
        state items = []
        state title = "One"
        state wide = false
        state tall = -1
        VStack(spacing: 0, alignment: .leading) {
            Text(title).frame(width: wide ? 200 : 100, height: 20).background(wide ? "#ff0000" : "#0000ff")
            ScrollView {
                List(spacing: 0) {
                    for item in items key item { ZStack { Image("row-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: item == tall ? 90 : 40) }
                }
            }.fillWidth().fillHeight()
        }.fillWidth().fillHeight()
        on rename() { title = "Two" }
        on widen() { wide = true }
        on grow() { tall = 0 }
        """, Self.items(0..<4))
        XCTAssertEqual(structural.records("rename", at: 1), 0)
        XCTAssertEqual(structural.records("widen", at: 2), 0)
        XCTAssertEqual(structural.records("grow", at: 3), structural.places)
        XCTAssertEqual(try XCTUnwrap(structural.tops(3.5)["row-1"]), 60 + 50 * Self.half, accuracy: 1e-6)

        let answers = try Probe("""
        state step = 0
        state shown = false
        state wide = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: 20, height: 20).margin(leading: shown ? 100 : 0).onChange(of: step) { if step > 1 { withAnimation(1) { shown = true } } }
            Image("b").frame(width: wide ? 60 : 20, height: 20).opacity(wide ? 1 : 0.5).margin(top: 40)
        }.fillWidth().fillHeight()
        on same() { withAnimation(1) { wide = false } }
        on widen() { wide = true }
        on advance() { step = step + 1 }
        """)
        XCTAssertEqual(answers.records("same", at: 0.5), 0)
        XCTAssertEqual(answers.records("widen", at: 1), 0)
        assertRect(answers.drawn["b"]?.frame, 0, 40, 60, 20)
        XCTAssertEqual(answers.records("advance", at: 2), 0)
        XCTAssertEqual(answers.records("advance", at: 3), answers.places)
        answers.paint(3.5)
        assertRect(answers.drawn["a"]?.frame, 100 * Self.half, 0, 20, 20)
    }

    func testAnAnswerAnimatesTheRestOfItsUpdate() throws {
        let probe = try Probe("""
        state on = false
        state shown = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: on ? 120 : 20, height: 20).opacity(on ? 1 : 0.5).margin(leading: shown ? 100 : 0).onChange(of: on) { withAnimation(1) { shown = true } }
            Rect().fill(on ? "#ff0000" : "#0000ff").cornerRadius(on ? 10 : 0).rotation(on ? 90 : 0).frame(width: 20, height: 20).margin(top: 50).id("box")
        }.fillWidth().fillHeight()
        on go() { on = true }
        """)
        let box = try probe.element("box")
        probe.run("go")
        for (time, progress) in [(1, 0), (1.5, Self.half)] as [(Double, Double)] {
            probe.paint(time)
            assertRect(probe.drawn["a"]?.frame, 100 * progress, 0, 20 + 100 * progress, 20)
            XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5 + 0.5 * progress, accuracy: 1e-6)
            let look = try XCTUnwrap(probe.screen.painter.animated(box)), ink = try XCTUnwrap(look.fill.ink)
            XCTAssertEqual(look.radii.tl, 10 * progress, accuracy: 1e-6)
            XCTAssertEqual(look.turn.angle, 90 * progress, accuracy: 1e-6)
            if progress == 0 { XCTAssertEqual(ink.b, 1, accuracy: 0.01) } else { XCTAssertGreaterThan(min(ink.r, ink.b), 0.1) }
        }
        probe.paint(2.1)
        assertRect(probe.drawn["a"]?.frame, 100, 0, 120, 20)
        XCTAssertNil(probe.screen.painter.animated(box))
    }

    func testAnAnswerStartsFromTheLastPictureAfterAnEarlierLayout() throws {
        let probe = try Probe("""
        state step = 0
        state wide = false
        state shown = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: wide ? 120 : 20, height: 20).opacity(wide ? 1 : 0.5).margin(leading: shown ? 100 : 0).onChange(of: step) { withAnimation(1) { shown = true } }
        }.fillWidth().fillHeight()
        on widen() { wide = true }
        on go() { step = 1 }
        """)
        probe.run("widen")
        probe.screen.relayout()
        probe.screen.down(CGPoint(x: 10, y: 10), button: 0, clicks: 1, modifiers: 0)
        probe.screen.up(CGPoint(x: 10, y: 10), button: 0, clicks: 1, modifiers: 0)
        probe.run("go")
        for (time, progress) in [(1, 0), (1.5, Self.half)] as [(Double, Double)] {
            probe.paint(time)
            assertRect(probe.drawn["a"]?.frame, 100 * progress, 0, 20 + 100 * progress, 20)
            XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).alpha, 0.5 + 0.5 * progress, accuracy: 1e-6)
        }
    }

    func testAMeasuredSizeAnimatesFromTheLastPicture() throws {
        let probe = try Probe("""
        state tall = false
        state box = null
        state shown = false
        VStack(spacing: 0, alignment: .leading) {
            Rect().frame(width: 20, height: tall ? 60 : 20).geometry($box).onChange(of: box.height) { if box.height > 20 { withAnimation(1) { shown = true } } }
            Image("a").frame(width: 20, height: 20).margin(leading: shown ? 100 : 0)
            Spacer()
        }.fillWidth().fillHeight()
        on go() { tall = true }
        """)
        probe.run("go")
        for (time, progress) in [(1, 0), (1.5, Self.half), (2.1, 1)] as [(Double, Double)] {
            probe.paint(time)
            assertRect(probe.drawn["a"]?.frame, 100 * progress, 20 + 40 * progress, 20, 20)
        }
    }

    func testRowsCreatedByScrollingStartInPlaceWhenTheListChanges() throws {
        let probe = try Probe(Self.rows("on cut() { items = slice(items, 0, 150) }", meta: "meta structuralAnimation = 1"), Self.items(0..<200))
        for (step, offset) in [1_000, 0].enumerated() {
            probe.scroll(to: CGFloat(offset))
            probe.paint(Double(step) / 60)
        }
        probe.scroll(to: 4_000)
        probe.run("cut")
        let shown = probe.tops(1)
        XCTAssertNotNil(shown["row-100"])
        for (name, top) in shown { XCTAssertEqual(top, Double((Int(name.dropFirst(4)) ?? 0) * 40 - 4_000), accuracy: 1e-6, name) }
    }

    func testANewUpdateContinuesFromWhatIsDrawn() throws {
        let probe = try Probe("""
        state on = false
        ZStack(alignment: .topLeading) {
            Image("a").frame(width: on ? 120 : 20, height: 20).opacity(on ? 1 : 0.5).margin(leading: on ? 100 : 0)
            Rect().fill(on ? "#ff0000" : "#0000ff").frame(width: 20, height: 20).margin(top: 50).id("box")
        }.fillWidth().fillHeight()
        on go(to) { withAnimation(1) { on = to } }
        """)
        let box = try probe.element("box")
        func look(_ time: Double) throws -> (frame: CGRect, alpha: Double, ink: Ink) {
            probe.paint(time)
            let drawn = try XCTUnwrap(probe.drawn["a"])
            return (drawn.frame, drawn.alpha, try XCTUnwrap(probe.screen.painter.shown(box).look.fill.ink))
        }
        probe.run("go", [.bool(true)])
        _ = try look(1)
        let middle = try look(1.5)
        assertRect(middle.frame, 100 * Self.half, 0, 20 + 100 * Self.half, 20)
        XCTAssertEqual(middle.alpha, 0.5 + 0.5 * Self.half, accuracy: 1e-6)
        XCTAssertGreaterThan(middle.ink.r, 0.1)
        XCTAssertGreaterThan(middle.ink.b, 0.1)
        probe.run("go", [.bool(false)])
        let turned = try look(1.5)
        assertRect(turned.frame, Double(middle.frame.minX), 0, Double(middle.frame.width), 20)
        XCTAssertEqual(turned.alpha, middle.alpha, accuracy: 1e-6)
        for (a, b) in [(turned.ink.r, middle.ink.r), (turned.ink.g, middle.ink.g), (turned.ink.b, middle.ink.b)] { XCTAssertEqual(a, b, accuracy: 1e-6) }
        let left = 1 - Self.half, back = try look(2)
        assertRect(back.frame, Double(middle.frame.minX) * left, 0, 20 + Double(middle.frame.width - 20) * left, 20)
        XCTAssertEqual(back.alpha, 0.5 + (middle.alpha - 0.5) * left, accuracy: 1e-6)
        XCTAssertLessThan(back.ink.r, middle.ink.r)
        XCTAssertGreaterThan(back.ink.b, middle.ink.b)
        let end = try look(2.6)
        assertRect(end.frame, 0, 0, 20, 20)
        XCTAssertEqual(end.alpha, 0.5, accuracy: 1e-6)
        XCTAssertEqual(end.ink.r, 0, accuracy: 0.01)
        XCTAssertEqual(end.ink.b, 1, accuracy: 0.01)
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

    func testRowsSlideWhenOneIsRemovedOrResized() throws {
        for animated in [true, false] {
            for (change, first, shift) in [("items = slice(items, 1)", 1, -40.0), ("tall = 0", 0, 50)] {
                let probe = try Probe(Self.list("on change() { \(Self.update(change, animated)) }", animated), Self.items(0..<4)), label = "\(change) \(animated)"
                probe.run("change")
                for (time, progress) in [(1, 0), (1.5, Self.half), (2.1, 1)] as [(Double, Double)] {
                    let tops = probe.tops(time)
                    XCTAssertEqual(tops.count, 4 - first, label)
                    for row in 1..<4 { XCTAssertEqual(try XCTUnwrap(tops["row-\(row)"]), Double(row) * 40 + shift * progress, accuracy: 1e-6, "\(label) \(row) \(time)") }
                }
            }
        }
    }

    func testVisibleRowsStayWhenRowsAboveThemChange() throws {
        for animated in [true, false] {
            for change in ["items = [901, 902] + items", "items = slice(items, 2)", "tall = 8"] {
                for running in [false, true] {
                    let label = "\(change), animated \(animated), running \(running)"
                    let probe = try Probe(Self.list("""
                    on above() { \(Self.update(change, animated)) }
                    on inside() { \(Self.update("items = slice(items, 0, 12) + [950] + slice(items, 12)", animated)) }
                    """, animated), Self.items(0..<40))
                    probe.scroll(to: 410)
                    let rest = probe.tops(0.5)
                    if running {
                        probe.run("inside")
                        probe.paint(1)
                    }
                    let before = probe.tops(1.5), offset = probe.screen.runtime.root.scrollOffset.y
                    probe.run("above")
                    let after = probe.tops(1.5)
                    XCTAssertGreaterThan(abs(probe.screen.runtime.root.scrollOffset.y - offset), 30, label)
                    for row in 10..<14 { XCTAssertEqual(try XCTUnwrap(after["row-\(row)"]), try XCTUnwrap(before["row-\(row)"]), accuracy: 1e-6, "\(label) \(row)") }
                    for (time, progress) in [(1.9, LoomTimingCurve(.named("easeOut")).value(at: 0.9)), (2.6, 1)] {
                        let shown = probe.tops(time)
                        for row in 10..<14 {
                            let moved = running && row >= 12 ? 40 * progress : 0
                            XCTAssertEqual(try XCTUnwrap(shown["row-\(row)"]), try XCTUnwrap(rest["row-\(row)"]) + moved, accuracy: 1e-6, "\(label) \(row) \(time)")
                        }
                    }
                }
            }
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
        for edge in ["", ".bendsBottom()"] {
            let probe = try Probe("""
            state items = []
            ScrollView {
                List(spacing: 0) {
                    for item in items key item {
                        if item % 100 == 0 { ZStack { Image("head-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: 30).sticky() }
                        else { ZStack { Image("row-\\(item)").fillWidth().fillHeight() }.fillWidth().frame(height: 40) }
                    }
                }
            }.fillWidth().fillHeight()\(edge)
            on add() { withAnimation(1) { items = [0, 901, 902] + slice(items, 1, 99) } }
            """, Self.items(0..<40))
            probe.scroll(to: 200)
            let before = probe.tops(0.5)
            XCTAssertEqual(before["head-0"], 0)
            probe.run("add")
            for time in [1, 1.5, 2.1] {
                let shown = probe.tops(time)
                XCTAssertEqual(try XCTUnwrap(shown["head-0"]), 0, accuracy: 1e-6, "\(edge) \(time)")
                for row in 5..<10 { XCTAssertEqual(try XCTUnwrap(shown["row-\(row)"]), try XCTUnwrap(before["row-\(row)"]), accuracy: 1e-6, "\(edge) \(row) \(time)") }
            }
        }
    }

    func testClicksAndAccessibilityUseTheFinalPlaceAtOnce() throws {
        let probe = try Probe("""
        state on = false
        ZStack(alignment: .topLeading) { Image("a").frame(width: 20, height: 20).onTap { emit("hit") }.accessibilityLabel("A").margin(leading: on ? 100 : 0).id("a") }.fillWidth().fillHeight()
        on go() { withAnimation(1) { on = true } }
        """)
        probe.run("go")
        probe.paint(1)
        assertRect(probe.drawn["a"]?.frame, 0, 0, 20, 20)
        assertRect(probe.screen.accessNodes().first { $0.element.style.id == "a" }?.frame, 100, 0, 20, 20)
        for x in [10.0, 110] {
            probe.screen.down(CGPoint(x: x, y: 10), button: 0, clicks: 1, modifiers: 0)
            probe.screen.up(CGPoint(x: x, y: 10), button: 0, clicks: 1, modifiers: 0)
            XCTAssertEqual(probe.events.count, x == 110 ? 1 : 0)
        }
    }

    func testTheDocumentDecidesWhatReducedMotionChanges() throws {
        LoomStandardLibrary.reduceMotionOverride = true
        defer { LoomStandardLibrary.reduceMotionOverride = nil }
        let probe = try Probe("""
        import motion
        state reduce = false from motion.reduced()
        state x = 0
        ZStack(alignment: .topLeading) { Image("a").frame(width: 20, height: 20).margin(leading: x) }.fillWidth().fillHeight()
        on go() { withAnimation(1) { x = 100 } }
        on ask() { if reduce { x = 0 } else { withAnimation(1) { x = 0 } } }
        """)
        XCTAssertTrue(probe.screen.reducesMotion)
        probe.run("go")
        probe.paint(1)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, 0)
        probe.paint(2.1)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, 100)
        probe.run("ask")
        probe.paint(3)
        XCTAssertEqual(try XCTUnwrap(probe.drawn["a"]).frame.minX, 0)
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
