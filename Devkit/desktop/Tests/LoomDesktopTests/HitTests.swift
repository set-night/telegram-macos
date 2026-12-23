@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class HitTests: XCTestCase {
    private struct Seen: Equatable {
        let element: ObjectIdentifier
        let id: String
    }

    private struct Random: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 31)
        }

        mutating func chance(_ one: Int) -> Bool { Int.random(in: 0..<one, using: &self) == 0 }
    }

    private let size = CGSize(width: 300, height: 260)

    private func open(_ source: String, rightToLeft: Bool = false) throws -> Screen {
        let screen = try Screen(document: try LoomCompiler.compile(source), title: "", size: size, state: [:], rightToLeft: rightToLeft)
        screen.frame(size, scale: 1, time: 0)
        screen.move(CGPoint(x: 1, y: 1), held: false)
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func seen(_ screen: Screen, _ p: CGPoint) -> [Seen] {
        var seen: [Seen] = []
        _ = screen.hit(p) { e in
            seen.append(Seen(element: ObjectIdentifier(e), id: e.style.id))
            return false
        }
        return seen
    }

    private func view(_ depth: Int, _ number: inout Int, _ random: inout Random) -> String {
        number += 1
        let id = number
        var text: String
        switch depth == 0 ? 6 + Int.random(in: 0..<3, using: &random) : Int.random(in: 0..<8, using: &random) {
        case 0, 1: text = "VStack(spacing: \(Int.random(in: 0..<6, using: &random)))"
        case 2, 3: text = "HStack(spacing: 2)"
        case 4: text = "ZStack"
        case 5: text = "ScrollView"
        case 6: text = "Text(\"view \(id)\")"
        case 7: text = "Rect()"
        default: text = "Media(\"none\")"
        }
        if !text.contains("\"") && !text.hasPrefix("Rect") {
            let views = (0..<Int.random(in: 1...4, using: &random)).map { _ in view(depth - 1, &number, &random) }
            let grouped = random.chance(3) ? ["if true {"] + views + ["}"] : views
            text += " {\n" + (text == "ScrollView" ? ["VStack {"] + grouped + ["}"] : grouped).joined(separator: "\n") + "\n}"
        } else if !text.hasPrefix("Text") || random.chance(3) {
            text += ".frame(width: \(Int.random(in: 4...90, using: &random)), height: \(Int.random(in: 4...60, using: &random)))"
        }
        if text.hasPrefix("ScrollView"), random.chance(2) { text += ".bendsBottom()" }
        if random.chance(4) { text += ".padding(\(Int.random(in: 1...8, using: &random)))" }
        if random.chance(5) { text += ".frame(width: \(Int.random(in: 10...120, using: &random)), height: \(Int.random(in: 10...80, using: &random)))" }
        if random.chance(7) { text += ".offset(x: \(Int.random(in: -40...40, using: &random)), y: \(Int.random(in: -30...30, using: &random)))" }
        if random.chance(9) { text += [".scale(1.4)", ".rotation(30)", ".rotation3D(50)"][Int.random(in: 0..<3, using: &random)] }
        if random.chance(8) { text += ".cornerRadius(5).clip()" }
        if random.chance(9) { text += ".zIndex(\(Int.random(in: -1...2, using: &random)))" }
        if random.chance(9) { text += random.chance(2) ? ".opacity(0)" : ".hidden(true)" }
        if random.chance(12) { text += ".shadow(4)" }
        return text + ".id(\"\(id)\")"
    }

    func testHitTestsFindTheSameViewsWithAndWithoutSkipping() throws {
        var found = 0
        for seed in 0..<120 {
            var random = Random(state: UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 &+ 7), number = 0
            let source = view(4, &number, &random)
            let screen = try open(source, rightToLeft: seed % 5 == 4)
            for step in 0..<3 {
                let points = (0..<120).map { _ in
                    CGPoint(x: (Double.random(in: -30...330, using: &random) * 2).rounded() / 2, y: (Double.random(in: -30...290, using: &random) * 2).rounded() / 2)
                }
                let skipping = points.map { seen(screen, $0) }
                screen.change(0) { _ = $0.flush() }
                XCTAssertTrue(skipping == points.map { seen(screen, $0) }, "seed \(seed), step \(step)\n\(source)")
                found += skipping.reduce(0) { $0 + $1.count }
                screen.frame(size, scale: 1, time: Double(step + 1))
                screen.scroll(points[0], dx: 0, dy: -15, precise: true)
            }
        }
        XCTAssertGreaterThan(found, 20_000)
    }

    func testAHitTestOpensOnlyViewsNearThePointer() throws {
        let screen = try open("""
        VStack(spacing: 0) {
            for row in range(40) key row {
                HStack(spacing: 0) { for cell in range(8) key cell { ZStack { Rect().frame(width: 10, height: 5) }.frame(width: 30, height: 6) } }
            }
        }
        """)
        func steps() -> Int {
            let before = screen.hitSteps
            _ = screen.hit(CGPoint(x: 150, y: 130)) { _ in false }
            return screen.hitSteps - before
        }
        let skipping = steps()
        screen.change(0) { _ = $0.flush() }
        let all = steps()
        XCTAssertGreaterThan(all, 640)
        XCTAssertLessThan(skipping, 100)
    }

    func testAViewReachesAsFarAsItsContent() throws {
        let screen = try open("""
        state wide = false
        VStack(spacing: 0) {
            HStack { Rect().frame(width: 20, height: 20) }.frame(width: 40, height: 40).id("holds")
            HStack { Rect().frame(width: wide ? 90 : 20, height: 20) }.frame(width: 40, height: 40).id("grows")
            HStack { Rect().frame(width: 20, height: 20).offset(x: 60) }.frame(width: 40, height: 40).id("offset")
            HStack { if true { Rect().frame(width: 90, height: 20) } }.frame(width: 40, height: 40).id("grouped")
            HStack { HStack { Rect().frame(width: 90, height: 20) }.clip().frame(width: 30, height: 30) }.frame(width: 40, height: 40).id("clipped")
            HStack { Rect().frame(width: 20, height: 20) }.frame(width: 40, height: 40).scale(2).id("scaled")
            HStack { HStack { Rect().frame(width: 90, height: 20) }.opacity(0) }.frame(width: 40, height: 40).id("unseen")
        }
        """)
        func widths() -> [String: Double] {
            var widths: [String: Double] = [:]
            screen.change(0) { runtime in
                runtime.root.forEachDescendant { e in
                    if !e.style.id.isEmpty { widths[e.style.id] = (e.renderObject as? Look)?.reach(at: runtime.stats.flushes)?.width }
                }
            }
            return widths
        }
        XCTAssertEqual(widths(), ["holds": 40, "grows": 40, "offset": 90, "grouped": 90, "clipped": 40, "scaled": 80])
        screen.show(["wide": .bool(true)])
        screen.frame(size, scale: 1, time: 1)
        XCTAssertEqual(widths()["grows"], 90)
        screen.change(0) { _ = $0.flush() }
        XCTAssertEqual(widths(), [:])
        screen.exit()
        screen.frame(size, scale: 1, time: 2)
        XCTAssertEqual(widths(), [:])
    }

    func testAViewThatMovedSinceTheLastFrameIsFoundWhereItIsNow() throws {
        let screen = try open("""
        state moved = false
        ZStack {
            HStack { Rect().frame(width: 20, height: 20).offset(x: moved ? 60 : 0).id("inner") }.frame(width: 40, height: 40)
        }
        """)
        func left() -> Int? { stride(from: 0, to: 300, by: 1).first { x in (0..<260).contains { y in screen.hit(CGPoint(x: x, y: y)) { $0.style.id == "inner" } != nil } } }
        let start = try XCTUnwrap(left())
        screen.change(0) {
            $0.set("moved", .bool(true))
            _ = $0.flush()
        }
        XCTAssertEqual(left(), start + 60)
        screen.frame(size, scale: 1, time: 1)
        XCTAssertEqual(left(), start + 60)
    }

    private func found(_ source: String, move: (Screen, Int) -> Void) throws -> [[String]] {
        let screen = try open(source)
        let points = stride(from: 1.0, to: 260, by: 3).flatMap { y in stride(from: 5.0, to: 300, by: 25).map { CGPoint(x: $0, y: y) } }
        return (0..<8).flatMap { step -> [[String]] in
            screen.frame(size, scale: 1, time: 1 + Double(step) / 10)
            let skipping = points.map { seen(screen, $0) }
            screen.change(0) { _ = $0.flush() }
            XCTAssertTrue(skipping == points.map { seen(screen, $0) }, "step \(step)\n\(source)")
            move(screen, step)
            return skipping.map { $0.map(\.id) }
        }
    }

    private func scrolled(_ source: String, by dy: Double) throws -> [[String]] {
        try found(source) { screen, _ in screen.scroll(CGPoint(x: 100, y: 100), dx: 0, dy: -dy, precise: true) }
    }

    func testRowsThatBendAtTheBottomEdgeAreFoundLikeStraightOnes() throws {
        func rows(_ bend: String) -> String {
            """
            ScrollView {
                VStack(spacing: 0, alignment: .leading) {
                    for row in range(40) key row {
                        HStack(spacing: 0) { Rect().frame(width: 40, height: 24).offset(x: row % 3 * 60, y: row % 2 * 8).id("cell \\(row)") }.id("row \\(row)")
                    }
                }
            }.frame(width: 260, height: 200)\(bend)
            """
        }
        let bent = try scrolled(rows(".bendsBottom()"), by: 37)
        XCTAssertEqual(bent, try scrolled(rows(""), by: 37))
        XCTAssertGreaterThan(Set(bent.joined()).count, 20)
    }

    func testAScrolledLazyGridWithSectionsIsSearchedCompletely() throws {
        let ids = Set(try scrolled("""
        ScrollView {
            LazyGrid(columns: 6, spacing: 4, cellHeight: 30) {
                for it in range(400) key it {
                    if it % 23 == 0 { Rect().frame(height: 18).fillWidth().section().sticky().id("section \\(it)") }
                    else { ZStack { Rect().frame(width: 20, height: 20).offset(x: it % 5 * 8).id("cell \\(it)") }.fillWidth().fillHeight() }
                }
            }.padding(h: 8)
        }.frame(width: 280, height: 220)
        """, by: 90).joined())
        XCTAssertGreaterThan(ids.filter { $0.hasPrefix("section") }.count, 3)
        XCTAssertGreaterThan(ids.filter { $0.hasPrefix("cell") }.count, 60)
    }

    func testPagesAreSearchedCompletelyWhileTheyChange() throws {
        let ids = Set(try found("""
        state page = 0
        Pager(selection: $page) {
            VStack(spacing: 0) { for row in range(8) key row { Rect().frame(width: 90, height: 20).offset(x: row * 12).id("first \\(row)") } }
            ScrollView { VStack(spacing: 0) { for row in range(30) key row { Rect().frame(width: 120, height: 20).id("second \\(row)") } } }
            ZStack { Rect().frame(width: 200, height: 150).id("third") }
        }.frame(width: 260, height: 200)
        """) { screen, step in if step == 1 || step == 4 { screen.show(["page": .int(step == 1 ? 1 : 2)]) } }.joined())
        for page in ["first", "second", "third"] { XCTAssertTrue(ids.contains { $0.hasPrefix(page) }, page) }
    }

    func testTheFacesOfATurningCubeAreFoundWhereTheyArePainted() throws {
        let ids = Set(try found("""
        state turned = 0.0
        ZStack {
            VStack(spacing: 0) { Rect().frame(width: 60, height: 20).offset(x: 30).id("one") }.frame(width: 100, height: 60)
            VStack(spacing: 0) { Rect().frame(width: 60, height: 20).offset(x: 30).id("two") }.frame(width: 100, height: 60)
        }.frame(width: 100, height: 60).cube(["progress": turned])
        """) { screen, step in screen.show(["turned": .double(Double(step + 1) / 8)]) }.joined())
        XCTAssertTrue(ids.isSuperset(of: ["one", "two"]))
    }

    func testASwipedRowIsFoundOutsideItsContainer() throws {
        let reportsLift = Screen.reportsLift
        Screen.reportsLift = true
        defer { Screen.reportsLift = reportsLift }
        let screen = try open("""
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Rect().frame(width: 120, height: 50).id("row").reveal(leading: [["id": "read", "title": "Read"]]) { emit("swipe", action) }
            }.frame(width: 120, height: 50)
        }
        """)
        var now = 0.0
        screen.clock.uptime = { now }
        func reach() -> Int { stride(from: 299, through: 0, by: -1).first { x in screen.hit(CGPoint(x: Double(x) + 0.5, y: 25)) { $0.style.id == "row" } != nil } ?? -1 }
        XCTAssertEqual(reach(), 119)
        for _ in 0..<10 {
            now += 0.05
            screen.scroll(CGPoint(x: 60, y: 25), dx: 6, dy: 0, precise: true)
        }
        let swiped = reach()
        XCTAssertGreaterThan(swiped, 140)
        screen.frame(size, scale: 1, time: now)
        XCTAssertEqual(reach(), swiped)
    }
}
