import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest
@testable import LoomUI

final class RowMotionRulesTests: XCTestCase {
    private let row = AnyHashable("row")
    private let old = CGRect(x: 0, y: 10, width: 100, height: 40)
    private let new = CGRect(x: 0, y: 70, width: 100, height: 40)

    private func rules(entry: String = "bits", clipping: String = "false") throws -> LoomRowMotionRules {
        LoomRowMotionRules(document: try LoomCompiler.compile("""
        meta duration = 0.3
        meta curve = "linear"
        meta resizeTolerance = 2
        func flag(bits, place) = floor(bits / place) % 2 == 1
        state entryDirectives = map(range(128), bits => \(entry))
        state clippingDirectives = map(range(32), bits => \(clipping))
        Spacer()
        """))
    }

    func testTheRulesComeFromTheDocument() throws {
        let rules = try rules()
        XCTAssertEqual(rules.duration, 0.3)
        XCTAssertEqual(rules.curve, "linear")
        XCTAssertEqual(rules.resizeTolerance, 2)
        XCTAssertEqual(rules.entryDirectives, Array(0 ..< 128))
        XCTAssertEqual(rules.clippingDirectives.count, 32)
    }

    func testAMissingOrShortTableIsEmpty() throws {
        for rules in [LoomRowMotionRules(document: nil), LoomRowMotionRules(document: try LoomCompiler.compile("""
        state entryDirectives = [1, 2]
        state clippingDirectives = [true]
        Spacer()
        """))] {
            XCTAssertEqual(rules.duration, 0.2)
            XCTAssertEqual(rules.curve, "easeOut")
            XCTAssertEqual(rules.resizeTolerance, 0.5)
            XCTAssertEqual(rules.entryDirectives, [Int](repeating: 0, count: 128))
            XCTAssertEqual(rules.clippingDirectives, [Bool](repeating: false, count: 32))
        }
    }

    func testEachFactOfARowSelectsItsOwnDirective() throws {
        let facts: [(Int, LoomRowMotionPlan, CGRect?, Bool)] = [
            (0, LoomRowMotionPlan(), nil, false),
            (1, LoomRowMotionPlan(slides: true), nil, false),
            (2, LoomRowMotionPlan(resizes: true), nil, false),
            (4, LoomRowMotionPlan(), old, false),
            (8, LoomRowMotionPlan(enterOffset: [row: 5]), nil, false),
            (16, LoomRowMotionPlan(), nil, true),
            (32, LoomRowMotionPlan(fadeIn: [row]), nil, false),
            (96, LoomRowMotionPlan(fadeIn: [row], fadeOut: [row]), nil, false),
            (0, LoomRowMotionPlan(fadeOut: [row]), nil, false),
            (0, LoomRowMotionPlan(fadeIn: ["other"], enterOffset: ["other": 5]), nil, false),
        ]
        for (index, plan, previous, hosted) in facts {
            let entry = try rules(entry: "bits == \(index) ? 4 : 0").entry(row, in: plan, from: previous, to: new, hosted: hosted, down: 1)
            XCTAssertTrue(entry.fades, "\(index)")
        }
    }

    func testADirectiveDecidesWhereARowStarts() throws {
        let plan = LoomRowMotionPlan(enterOffset: [row: 5])
        func entry(_ directive: Int, _ plan: LoomRowMotionPlan, from previous: CGRect?, down: CGFloat = 1) throws -> LoomRowMotionRules.Entry {
            try rules(entry: "\(directive)").entry(row, in: plan, from: previous, to: new, hosted: false, down: down)
        }
        XCTAssertEqual(try entry(0, plan, from: old), .init(start: nil, entering: false, fades: false))
        XCTAssertEqual(try entry(1, plan, from: old), .init(start: old, entering: false, fades: false))
        XCTAssertEqual(try entry(1, plan, from: nil), .init(start: nil, entering: false, fades: false))
        XCTAssertEqual(try entry(2, plan, from: old), .init(start: new.offsetBy(dx: 0, dy: 5), entering: true, fades: false))
        XCTAssertEqual(try entry(2, plan, from: old, down: -1).start, new.offsetBy(dx: 0, dy: -5))
        XCTAssertEqual(try entry(2, LoomRowMotionPlan(), from: old), .init(start: nil, entering: true, fades: false))
        XCTAssertEqual(try entry(3, plan, from: old), .init(start: old, entering: true, fades: false))
        XCTAssertEqual(try entry(4, plan, from: old), .init(start: nil, entering: false, fades: true))
    }

    func testARowReshapesBeyondTheTolerance() throws {
        let rules = try rules()
        XCTAssertFalse(rules.reshapes(from: old, to: new))
        XCTAssertFalse(rules.reshapes(from: old, to: CGRect(x: 0, y: 0, width: 102, height: 38)))
        XCTAssertTrue(rules.reshapes(from: old, to: CGRect(x: 0, y: 0, width: 103, height: 40)))
        XCTAssertTrue(rules.reshapes(from: old, to: CGRect(x: 0, y: 0, width: 100, height: 37)))
        XCTAssertFalse(rules.resizes(from: 40, to: 42))
        XCTAssertTrue(rules.resizes(from: 40, to: 43))
    }

    func testClippingFollowsItsTable() throws {
        let clipped = LoomRowMotionPlan(clips: [row])
        for (index, plan, was, hosted) in [(3, LoomRowMotionPlan(), false, false), (7, LoomRowMotionPlan(), false, true), (11, LoomRowMotionPlan(), true, false), (19, clipped, false, false), (31, clipped, true, true)] {
            XCTAssertTrue(try rules(clipping: "bits == \(index)").clips(row, in: plan, wasClipping: was, hosted: hosted), "\(index)")
            XCTAssertFalse(try rules(clipping: "bits != \(index)").clips(row, in: plan, wasClipping: was, hosted: hosted), "\(index)")
        }
    }

    func testTheClipIsWiderThanTheRowAndKeepsItsTop() {
        let row = CGRect(x: 10, y: 20, width: 100, height: 40)
        XCTAssertEqual(LoomRowMotionRules.clipArea(of: row, height: 60, down: 1), CGRect(x: -90, y: 20, width: 300, height: 60))
        XCTAssertEqual(LoomRowMotionRules.clipArea(of: row, height: 60, down: -1), CGRect(x: -90, y: 0, width: 300, height: 60))
    }

    func testSmallMovesAreNotAnimated() {
        XCTAssertFalse(LoomRowMotionRules.isVisible(CGPoint(x: 0.25, y: -0.25)))
        XCTAssertTrue(LoomRowMotionRules.isVisible(CGPoint(x: -0.3, y: 0)))
        XCTAssertTrue(LoomRowMotionRules.isVisible(CGPoint(x: 0, y: -0.3)))
        XCTAssertNil(LoomRowMotionRules.innerShift(from: 10, carried: 10.5))
        XCTAssertEqual(LoomRowMotionRules.innerShift(from: 10, carried: 12), -2)
        XCTAssertEqual(LoomRowMotionRules.anchor(of: old, centered: false), CGPoint(x: 50, y: 10))
        XCTAssertEqual(LoomRowMotionRules.anchor(of: old, centered: true), CGPoint(x: 50, y: 30))
    }

    func testTheAnimationsThatMoveALayer() {
        for path in ["position", "position.y", "transform.scale", "bounds", "bounds.size"] { XCTAssertTrue(LoomRowMotionRules.moves(keyPath: path), path) }
        for path in ["opacity", "boundsOrigin", "contents"] { XCTAssertFalse(LoomRowMotionRules.moves(keyPath: path), path) }
    }

    func testPlansMerge() {
        var plan = LoomRowMotionPlan(fadeIn: ["a"], enterOffset: ["a": 1, "b": 2], anchor: "first")
        plan.merge(LoomRowMotionPlan(slides: true, resizes: true, fadeIn: ["b"], fadeOut: ["c"], enterOffset: ["b": 3], follows: true, anchor: "second", clips: ["d"]))
        XCTAssertTrue(plan.slides && plan.resizes && plan.follows)
        XCTAssertEqual(plan.fadeIn, ["a", "b"])
        XCTAssertEqual(plan.fadeOut, ["c"])
        XCTAssertEqual(plan.enterOffset, ["a": 1, "b": 3])
        XCTAssertEqual(plan.anchor, "first")
        XCTAssertEqual(plan.clips, ["d"])
        XCTAssertTrue(LoomRowMotionPlan(follows: true, anchor: "a", clips: ["a"]).isEmpty)
        for plan in [LoomRowMotionPlan(slides: true), LoomRowMotionPlan(resizes: true), LoomRowMotionPlan(fadeIn: ["a"]), LoomRowMotionPlan(fadeOut: ["a"]), LoomRowMotionPlan(enterOffset: ["a": 1])] {
            XCTAssertFalse(plan.isEmpty)
        }
    }

    func testTheKeepMarginReturnsAfterTheLastMotion() throws {
        var margin = LoomKeepMargin()
        XCTAssertNil(margin.release())
        XCTAssertFalse(margin.raise(200, to: 200))
        XCTAssertNil(margin.release())
        XCTAssertTrue(margin.raise(120, to: 200))
        let first = try XCTUnwrap(margin.release())
        XCTAssertTrue(margin.raise(200, to: 300))
        let second = try XCTUnwrap(margin.release())
        XCTAssertNil(margin.restore(first, current: 300))
        XCTAssertEqual(margin.restore(second, current: 300), 120)
        XCTAssertNil(margin.release())
    }

    func testAnEarlierMotionDoesNotRestoreTheMarginOfALaterOne() throws {
        var margin = LoomKeepMargin()
        XCTAssertTrue(margin.raise(120, to: 200))
        let first = try XCTUnwrap(margin.release())
        XCTAssertFalse(margin.raise(200, to: 200))
        let second = try XCTUnwrap(margin.release())
        XCTAssertNil(margin.restore(first, current: 200))
        XCTAssertEqual(margin.restore(second, current: 200), 120)
    }

    func testAKeepMarginChangedElsewhereIsLeftAlone() throws {
        for current in [150, nil] as [CGFloat?] {
            var margin = LoomKeepMargin()
            XCTAssertTrue(margin.raise(120, to: 200))
            XCTAssertNil(margin.restore(try XCTUnwrap(margin.release()), current: current))
            XCTAssertNil(margin.release())
        }
    }

    func testAGlideTrackIsReusedForTheSamePath() {
        let track = LoomInstalledGlide(times: [2, 3, 6], values: [0, 5, 10], base: 100)
        XCTAssertEqual(track.keyTimes, [0, 0.25, 1])
        XCTAssertEqual(track.span, 4)
        XCTAssertTrue(track.matches([2, 3, 6], [0, 5, 10], base: 100))
        XCTAssertTrue(track.matches([2, 3, 6], [20, 25, 30], base: 80))
        XCTAssertFalse(track.matches([2, 3, 6], [0, 5, 10], base: 80))
        XCTAssertFalse(track.matches([2, 3, 6.1], [0, 5, 10], base: 100))
        XCTAssertFalse(track.matches([2, 3], [0, 5], base: 100))
        XCTAssertFalse(track.matches([2, 3, 6, 7], [0, 5, 10, 11], base: 100))
    }

    func testAStillGlideIsNotAnimated() {
        XCTAssertFalse(LoomInstalledGlide.moves([5], at: []))
        XCTAssertFalse(LoomInstalledGlide.moves([0.01, -0.01], at: [1, 2]))
        XCTAssertTrue(LoomInstalledGlide.moves([0, -0.02], at: [1, 2]))
        XCTAssertEqual(LoomInstalledGlide(times: [1, 1], values: [5, 5], base: 0).span, 1.0 / 240)
    }
}
