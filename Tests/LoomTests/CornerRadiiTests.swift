import LoomCore
import XCTest

final class CornerRadiiTests: XCTestCase {
    private func radii(_ values: [String: Value], fallback: CGFloat = 0) throws -> LoomCornerRadii {
        try XCTUnwrap(LoomCornerRadii(.record(LoomRecord(values)), fallback: fallback))
    }

    private func list(_ r: LoomCornerRadii) -> [CGFloat] { [r.topLeading, r.topTrailing, r.bottomLeading, r.bottomTrailing] }

    func testACornerTakesItsOwnRadiusThenTheCommonOneThenTheViewsOne() throws {
        XCTAssertEqual(try list(radii([:], fallback: 7)), [7, 7, 7, 7])
        XCTAssertEqual(try list(radii(["all": 9, "topTrailing": 3], fallback: 7)), [9, 3, 9, 9])
        XCTAssertEqual(try list(radii(["topLeading": 1, "bottomLeading": -4, "bottomTrailing": 2], fallback: 7)), [1, 7, 0, 2])
        XCTAssertNil(LoomCornerRadii(.double(8), fallback: 7))
    }

    func testTheCurveNamesHowTheCornersAreDrawn() throws {
        for (name, flags) in ["continuous": [true, false, false], "drawn": [false, true, false], "path": [false, false, true], "other": [false, false, false]] {
            let r = try radii(["curve": .string(name)])
            XCTAssertEqual([r.continuous, r.drawn, r.masked], flags, name)
        }
        XCTAssertTrue(try radii([:]).clampsToBounds)
        XCTAssertTrue(try radii(["clamp": .bool(true)]).clampsToBounds)
        XCTAssertFalse(try radii(["clamp": .bool(false)]).clampsToBounds)
    }

    func testEqualCornersShareOneRadiusAndSquareOnesDoNotCount() throws {
        XCTAssertEqual(try radii(["all": 6, "topLeading": 0]).uniform, 6)
        XCTAssertEqual(try radii([:]).uniform, 0)
        XCTAssertNil(try radii(["all": 6, "bottomTrailing": 5]).uniform)
    }

    func testCornersStopAtHalfTheShorterSide() throws {
        let r = try radii(["all": 40, "topLeading": 8])
        XCTAssertEqual(list(r.fitted(in: CGSize(width: 100, height: 60))), [8, 30, 30, 30])
        XCTAssertEqual(list(r.fitted(in: CGSize(width: 100, height: 60), inset: 5)), [3, 30, 30, 30])
        XCTAssertEqual(list(r.fitted(in: CGSize(width: 100, height: 60), inset: 20)), [0, 20, 20, 20])
        XCTAssertEqual(list(r.fitted(in: .zero)), [0, 0, 0, 0])
    }

    func testAPathShrinksItsCornersTogetherOnlyWhenOneSideIsTooShort() throws {
        let size = CGSize(width: 100, height: 60)
        XCTAssertEqual(try list(radii(["topLeading": 50, "curve": "path"]).fitted(in: size)), [50, 0, 0, 0])
        XCTAssertEqual(try list(radii(["topLeading": 80, "topTrailing": 45, "curve": "path"]).fitted(in: CGSize(width: 100, height: 200))), [64, 36, 0, 0])
        XCTAssertEqual(try list(radii(["bottomLeading": 80, "bottomTrailing": 45, "curve": "path"]).fitted(in: CGSize(width: 100, height: 200))), [0, 0, 64, 36])
        XCTAssertEqual(try list(radii(["topLeading": 40, "bottomLeading": 80, "curve": "path"]).fitted(in: size)), [20, 0, 40, 0])
        XCTAssertEqual(try list(radii(["topTrailing": 40, "bottomTrailing": 80, "curve": "path"]).fitted(in: size)), [0, 20, 0, 40])
        XCTAssertEqual(try list(radii(["all": 10, "curve": "path"]).fitted(in: size, inset: 4)), [6, 6, 6, 6])
    }

    func testTheOutlineRunsAroundTheBoxFromTheTopLeadingCorner() throws {
        let r = try radii(["topLeading": 1, "topTrailing": 2, "bottomTrailing": 3, "bottomLeading": 4])
        let outline = r.outline(CGRect(x: 10, y: 20, width: 100, height: 60))
        XCTAssertEqual(outline.start, CGPoint(x: 11, y: 20))
        XCTAssertEqual(outline.sides.map(\.end), [CGPoint(x: 108, y: 20), CGPoint(x: 110, y: 77), CGPoint(x: 14, y: 80), CGPoint(x: 10, y: 21)])
        XCTAssertEqual(outline.sides.map(\.corner), [CGPoint(x: 110, y: 20), CGPoint(x: 110, y: 80), CGPoint(x: 10, y: 80), CGPoint(x: 10, y: 20)])
        XCTAssertEqual(outline.sides.map(\.next), [CGPoint(x: 110, y: 22), CGPoint(x: 107, y: 80), CGPoint(x: 10, y: 76), CGPoint(x: 11, y: 20)])
        XCTAssertEqual(outline.sides.map(\.radius), [2, 3, 4, 1])
        let inner = r.outline(CGRect(x: 10, y: 20, width: 100, height: 60), inset: 1)
        XCTAssertEqual(inner.start, CGPoint(x: 11, y: 21))
        XCTAssertEqual(inner.sides.map(\.radius), [1, 2, 3, 0])
    }
}
