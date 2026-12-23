import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest
@testable import LoomUI

final class ReorderDragTests: XCTestCase {
    private var runtime: LoomRuntime!
    private var element: Element { runtime.root }

    override func setUpWithError() throws { runtime = try load("Rect()") }

    override func tearDown() { runtime = nil }

    private func load(_ source: String) throws -> LoomRuntime {
        let runtime = LoomRuntime(document: try LoomCompiler.compile(source, trust: .app), trust: .app)
        _ = runtime.flush()
        return runtime
    }

    private func drag(from: Int = 2, range: ClosedRange<Int> = 0...5, horizontal: Bool = false, hold: Bool = false, grid: Bool = false, lazy: Bool = false) -> LoomReorderDrag {
        let drag = LoomReorderDrag(forEach: element, group: element, container: element, from: from, down: CGPoint(x: 50, y: 110), rowTop: 100, rowBottom: 140, horizontal: horizontal, hold: hold, grid: grid, lazy: lazy)
        drag.range = range
        return drag
    }

    func testARowLiftsWhenThePointerLeavesIt() {
        let vertical = drag()
        XCTAssertEqual(vertical.drag(to: CGPoint(x: 500, y: 100)), .ignored)
        XCTAssertEqual(vertical.drag(to: CGPoint(x: 50, y: 99)), .lift)
        XCTAssertEqual(vertical.drag(to: CGPoint(x: 50, y: 139)), .ignored)
        XCTAssertEqual(vertical.drag(to: CGPoint(x: 50, y: 140)), .lift)
        let horizontal = drag(horizontal: true)
        XCTAssertEqual(horizontal.drag(to: CGPoint(x: 120, y: 500)), .ignored)
        XCTAssertEqual(horizontal.drag(to: CGPoint(x: 140, y: 110)), .lift)
    }

    func testAGridCellLiftsAfterFourPoints() {
        let grid = drag(grid: true)
        XCTAssertEqual(grid.drag(to: CGPoint(x: 54, y: 110)), .ignored)
        XCTAssertEqual(grid.drag(to: CGPoint(x: 53, y: 113)), .lift)
    }

    func testAHeldRowWaitsForAStillPointer() {
        let held = drag(hold: true)
        XCTAssertEqual(held.drag(to: CGPoint(x: 52, y: 108)), .ignored)
        XCTAssertTrue(held.holdStill())
        XCTAssertEqual(held.down, CGPoint(x: 52, y: 108))
        XCTAssertEqual(held.drag(to: CGPoint(x: 55, y: 108)), .ignored)
        XCTAssertFalse(held.holdStill())
        XCTAssertEqual(held.drag(to: CGPoint(x: 52, y: 111)), .ignored)
        XCTAssertFalse(held.holdStill())
        XCTAssertEqual(held.down, CGPoint(x: 52, y: 108))
    }

    func testALiftedRowFollowsUntilItLands() {
        let row = drag()
        XCTAssertEqual(row.release(), .discarded)
        row.active = true
        XCTAssertEqual(row.drag(to: row.down), .follow)
        XCTAssertEqual(row.release(), .drop)
        row.landing = true
        XCTAssertEqual(row.drag(to: .zero), .ignored)
        XCTAssertEqual(row.release(), .landing)
    }

    func testThePlateFollowsThePointerAlongTheLine() {
        let start = CGPoint(x: 7, y: 100)
        let vertical = drag()
        XCTAssertEqual(vertical.plateOrigin(from: start, pointer: CGPoint(x: 90, y: 130.4), contentStart: nil), CGPoint(x: 7, y: 120))
        XCTAssertEqual(vertical.plateOrigin(from: start, pointer: CGPoint(x: 90, y: -40), contentStart: nil), CGPoint(x: 7, y: 0))
        XCTAssertEqual(vertical.plateOrigin(from: start, pointer: CGPoint(x: 90, y: -40), contentStart: -30), CGPoint(x: 7, y: -30))
        XCTAssertNil(vertical.plateOrigin(from: start, pointer: CGPoint(x: 90, y: 110.3), contentStart: nil))
        let horizontal = drag(horizontal: true)
        XCTAssertEqual(horizontal.plateOrigin(from: start, pointer: CGPoint(x: -100, y: 0), contentStart: nil), CGPoint(x: -50, y: 100))
        XCTAssertEqual(horizontal.plateOrigin(from: start, pointer: CGPoint(x: -100, y: 0), contentStart: 12), CGPoint(x: 12, y: 100))
    }

    func testAGridPlateFollowsInBothDirections() {
        let grid = drag(grid: true)
        XCTAssertNil(grid.plateOrigin(from: .zero, pointer: CGPoint(x: 60, y: 90), contentStart: 0))
        grid.startOrigin = CGPoint(x: 40, y: 100)
        XCTAssertEqual(grid.plateOrigin(from: .zero, pointer: CGPoint(x: 0.4, y: -90), contentStart: 0), CGPoint(x: -10, y: -100))
    }

    func testOnlyTheFirstStepOfAPlainRowSprings() {
        XCTAssertTrue(drag().springsToPointer)
        XCTAssertTrue(drag(hold: true).springsToPointer)
        XCTAssertTrue(drag(horizontal: true).springsToPointer)
        XCTAssertFalse(drag(horizontal: true, hold: true).springsToPointer)
        XCTAssertFalse(drag(grid: true).springsToPointer)
        let followed = drag()
        followed.followed = true
        XCTAssertFalse(followed.springsToPointer)
    }

    func testOnlyAPlainVerticalRowFillsItsGap() {
        XCTAssertTrue(drag().fillsGap)
        XCTAssertFalse(drag(hold: true).fillsGap)
        XCTAssertFalse(drag(horizontal: true).fillsGap)
    }

    func testTheListScrollsByTheDistanceOutsideIt() {
        let frame = CGRect(x: 10, y: 20, width: 100, height: 200)
        XCTAssertEqual(drag().scrollStep(CGPoint(x: 0, y: 12), in: frame), -8)
        XCTAssertEqual(drag().scrollStep(CGPoint(x: 0, y: 225), in: frame), 5)
        XCTAssertEqual(drag().scrollStep(CGPoint(x: 0, y: 100), in: frame), 0)
        XCTAssertEqual(drag(horizontal: true).scrollStep(CGPoint(x: 4, y: 100), in: frame), -6)
        XCTAssertEqual(drag(horizontal: true).scrollStep(CGPoint(x: 113, y: 0), in: frame), 3)
    }

    func testTheHoleStaysInsideItsRange() {
        let row = drag(range: 1...4)
        XCTAssertEqual(row.reachableHole(0) { _ in false }, 1)
        XCTAssertEqual(row.reachableHole(9) { _ in false }, 4)
        XCTAssertFalse(row.moved)
        row.hole = 3
        XCTAssertTrue(row.moved)
    }

    func testALazyHoleStopsBeforeARowThatCannotMove() {
        let row = drag(range: 0...9, lazy: true)
        var asked: [Int] = []
        XCTAssertEqual(row.reachableHole(7) { asked.append($0); return $0 != 5 }, 4)
        XCTAssertEqual(asked, [3, 4, 5])
        XCTAssertEqual(row.reachableHole(0) { $0 != 0 }, 1)
        XCTAssertEqual(row.reachableHole(4) { _ in true }, 4)
        XCTAssertEqual(row.reachableHole(2) { _ in false }, 2)
    }

    func testTheLiftTakesTheCornersOfItsCard() {
        let slot = CGRect(x: 10, y: 100, width: 200, height: 40)
        let inside = LoomReorderDrag.liftShape(card: CGRect(x: 10, y: 0, width: 200, height: 300), corner: 12, slot: slot)
        XCTAssertEqual(inside.rect, .zero)
        XCTAssertEqual(inside.radius, 12)
        let top = LoomReorderDrag.liftShape(card: CGRect(x: 10, y: 100, width: 200, height: 300), corner: 12, slot: slot)
        XCTAssertEqual(top.rect, CGRect(x: 0, y: 0, width: 200, height: 300))
        let bottom = LoomReorderDrag.liftShape(card: CGRect(x: 10, y: 0, width: 200, height: 151), corner: 12, slot: slot)
        XCTAssertEqual(bottom.rect, CGRect(x: 0, y: -100, width: 200, height: 151))
        XCTAssertNotEqual(LoomReorderDrag.liftShape(card: CGRect(x: 11, y: 0, width: 200, height: 300), corner: 12, slot: slot).rect, .zero)
        XCTAssertNotEqual(LoomReorderDrag.liftShape(card: CGRect(x: 9, y: 0, width: 200, height: 300), corner: 12, slot: slot).rect, .zero)
        XCTAssertEqual(LoomReorderDrag.liftShape(card: CGRect(x: 10, y: 100, width: 200, height: 16), corner: 12, slot: slot).radius, 8)
        XCTAssertEqual(LoomReorderDrag.liftShape(card: CGRect(x: 10, y: 100, width: 6, height: 40), corner: 12, slot: slot).radius, 3)
    }

    func testARowOffersTheMovesItsRangeAllows() {
        func names(_ index: Int, _ horizontal: Bool = false) -> [String] {
            LoomReorderMove.available(at: index, in: 1...3, horizontal: horizontal).map { "\($0.offset) \($0.key) \($0.fallback)" }
        }
        let up = "-1 VoiceOver.Common.MoveUp Move Up", down = "1 VoiceOver.Common.MoveDown Move Down"
        XCTAssertEqual(names(1), [down])
        XCTAssertEqual(names(2), [up, down])
        XCTAssertEqual(names(3), [up])
        XCTAssertEqual(names(2, true), ["-1 VoiceOver.Common.MoveEarlier Move Earlier", "1 VoiceOver.Common.MoveLater Move Later"])
        XCTAssertEqual(LoomReorderMove.available(at: 1, in: 1...1, horizontal: false), [])
    }

    func testAMoveWithoutATranslationKeepsItsEnglishName() {
        let move = LoomReorderMove(offset: 1, key: "k", fallback: "Move Down")
        XCTAssertEqual(move.title("k"), "Move Down")
        XCTAssertEqual(move.title("Nach unten"), "Nach unten")
    }

    func testTheNearestScrollViewAndCard() throws {
        let runtime = try load("""
        ScrollView {
            ScrollView(.horizontal) {
                VStack {
                    VStack {
                        VStack { Rect().id("row") }.cornerRadius(8)
                    }.clip()
                }.cornerRadius(8).clip().id("card")
            }.id("strip")
        }.id("list")
        """)
        var named: [String: Element] = [:]
        runtime.root.forEachDescendant { named[$0.style.id] = $0 }
        named[runtime.root.style.id] = runtime.root
        let row = try XCTUnwrap(named["row"]), strip = try XCTUnwrap(named["strip"]), list = try XCTUnwrap(named["list"])
        XCTAssertTrue(row.reorderScroll(horizontal: false) === list)
        XCTAssertTrue(row.reorderScroll(horizontal: true) === strip)
        XCTAssertTrue(strip.reorderScroll(horizontal: true) === strip)
        XCTAssertNil(list.reorderScroll(horizontal: true))
        XCTAssertTrue(row.roundedClip === named["card"])
        XCTAssertNotNil(row.roundedClip)
        XCTAssertNil(strip.roundedClip)
    }
}
