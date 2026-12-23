import LoomCompiler
@testable import LoomCore
import XCTest

final class UpdateMotionTests: XCTestCase {
    private final class Stage {
        let session: LoomLayoutSession
        let motion: LoomUpdateMotion
        private(set) var kept: [String: (frame: CGRect, opacity: CGFloat)] = [:]

        init(_ source: String, _ state: [String: Value] = [:]) throws {
            let document = try LoomCompiler.compile(source)
            session = LoomLayoutSession(document: document, state: state, measurer: FixedMeasurer(), visibleRowsOnly: true)
            motion = LoomUpdateMotion(document)
            motion.keep = { [weak self] in
                if !$0.style.id.isEmpty { self?.kept[$0.style.id] = ($0.frame, $0.style.opacity) }
            }
            session.updateMotion = motion
            _ = update()
        }

        func update(_ changes: [String: Value] = [:], animation: Double = 0) -> LoomAnimatedUpdate? {
            kept = [:]
            for (name, value) in changes { session.runtime.set(name, value, animation: animation) }
            _ = session.layout(in: CGSize(width: 200, height: 200))
            return motion.take()
        }
    }

    private static func page(_ meta: String = "") -> String {
        """
        \(meta)
        state wide = false
        state more = false
        state title = "One"
        VStack(spacing: 0, alignment: .leading) {
            if more { Rect().frame(width: 10, height: 30) }
            Rect().frame(width: wide ? 80 : 40, height: 20).opacity(wide ? 1 : 0.5).id("box")
            Text(title).id("title")
            Spacer()
        }.fillWidth().fillHeight()
        """
    }

    private static let list = """
    meta structuralAnimation = 0.3
    state items = []
    state tall = 0
    ScrollView { VStack(spacing: 0) { Rect().fillWidth().frame(height: 20); List(spacing: 0) { for item in items key item { Rect().fillWidth().frame(height: item == tall ? 80 : 40).id("row-\\(item)") } }.id("list") }.id("column") }.id("scroll").fillWidth().fillHeight()
    """

    private static func items(_ range: Range<Int>) -> [String: Value] { ["items": .list(range.map { .int($0) })] }

    func testTheOldPlaceAndLookAreKeptBeforeAnAnimatedUpdate() throws {
        let stage = try Stage(Self.page())
        let update = try XCTUnwrap(stage.update(["wide": .bool(true)], animation: 0.5))
        XCTAssertTrue(update.animatesEverything)
        XCTAssertEqual(update.curve, LoomCurve(kind: .timing("easeOut"), duration: 0.5, delay: 0))
        XCTAssertEqual(stage.kept["box"]?.frame.width, 40)
        XCTAssertEqual(stage.kept["box"]?.opacity, 0.5)
        XCTAssertNil(stage.motion.take())
    }

    func testOtherUpdatesKeepNothing() throws {
        let stage = try Stage(Self.page())
        XCTAssertNil(stage.update(["wide": .bool(true)]))
        XCTAssertNil(stage.update(["more": .bool(true)]))
        XCTAssertTrue(stage.kept.isEmpty)
    }

    func testStructuralAnimationNeedsAChangeOfTheStructure() throws {
        let stage = try Stage(Self.page("meta structuralAnimation = 0.3"))
        XCTAssertEqual(stage.motion.structuralAnimation, 0.3)
        XCTAssertNil(stage.update(["wide": .bool(true)]))
        XCTAssertNil(stage.update(["title": .string("Two")]))
        for more in [true, false] {
            let update = try XCTUnwrap(stage.update(["more": .bool(more)]))
            XCTAssertFalse(update.animatesEverything)
            XCTAssertEqual(update.curve.duration, 0.3)
            XCTAssertEqual(stage.kept["box"]?.frame.minY, more ? 0 : 30)
        }
        XCTAssertEqual(try XCTUnwrap(stage.update(["more": .bool(true)], animation: 0.5)).animatesEverything, true)
    }

    func testAHostCanSetItsOwnDefault() throws {
        let stage = try Stage(Self.page())
        stage.motion.structuralAnimation = 0.2
        XCTAssertEqual(stage.update(["more": .bool(true)])?.curve.duration, 0.2)
    }

    func testRowsThatChangeTheirNumberOrHeightAreStructural() throws {
        let stage = try Stage(Self.list, Self.items(1..<30))
        XCTAssertNotNil(stage.update(Self.items(0..<30)))
        XCTAssertNotNil(stage.update(["tall": .int(2)]))
        XCTAssertNil(stage.update())
    }

    func testScrollingIsNoUpdate() throws {
        let stage = try Stage(Self.list, Self.items(1..<500))
        for offset in [4_000, 100, 9_000, 9_050] {
            stage.session.runtime.root.scrollOffset.y = CGFloat(offset)
            XCTAssertNil(stage.update(), "\(offset)")
        }
    }

    func testTheShiftOfTheScrollPositionBelongsToTheRows() throws {
        let stage = try Stage(Self.list, Self.items(2..<60))
        let scroll: Element = stage.session.runtime.root
        scroll.scrollOffset.y = 400
        XCTAssertNil(stage.update())
        let update = try XCTUnwrap(stage.update(Self.items(0..<60)))
        XCTAssertEqual(scroll.scrollOffset.y, 480)
        XCTAssertEqual(update.shift(in: scroll), CGPoint(x: 0, y: 80))
        let column = try XCTUnwrap(scroll.layoutChildren.first), list = column.layoutChildren[1]
        XCTAssertTrue(update.holdsRows(column))
        XCTAssertTrue(update.holdsRows(list))
        XCTAssertFalse(update.holdsRows(column.layoutChildren[0]))
        XCTAssertFalse(update.holdsRows(try XCTUnwrap(list.layoutChildren.first)))
    }
}
