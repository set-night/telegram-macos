import Foundation
@testable import LoomCore
import XCTest

final class BoxEffectsTests: XCTestCase {
    func testAShadowFallsAThirdOfItsRadiusUnlessToldOtherwise() throws {
        let plain = try XCTUnwrap(LoomDropShadow(.record([:])))
        XCTAssertEqual([plain.radius, plain.opacity, plain.x, plain.y], [6, 0.18, 0, 2])
        XCTAssertNil(plain.color)
        XCTAssertFalse(plain.followsContent)
        let chosen = try XCTUnwrap(LoomDropShadow(.record(["color": .string("red"), "radius": .int(9), "x": .double(2), "opacity": .double(0.5), "path": .bool(false)])))
        XCTAssertEqual([chosen.radius, chosen.opacity, chosen.x, chosen.y], [9, 0.5, 2, 3])
        XCTAssertEqual(chosen.color, ColorRef(string: "red"))
        XCTAssertTrue(chosen.followsContent)
        XCTAssertEqual(LoomDropShadow(.record(["y": .int(-4), "path": .bool(true)]))?.y, -4)
        XCTAssertEqual(LoomDropShadow(.record(["path": .bool(true)]))?.followsContent, false)
        XCTAssertNil(LoomDropShadow(.null))
    }

    func testBorderSidesMeetWithoutCoveringACornerTwice() throws {
        let all = LoomBorderEdges.rects(.record(["top": .int(2), "bottom": .int(3), "leading": .int(4), "trailing": .int(5)]), in: CGSize(width: 60, height: 40))
        XCTAssertEqual(all, [
            CGRect(x: 0, y: 0, width: 60, height: 2), CGRect(x: 0, y: 37, width: 60, height: 3),
            CGRect(x: 0, y: 2, width: 4, height: 35), CGRect(x: 55, y: 2, width: 5, height: 35)
        ])
        let one = LoomBorderEdges.rects(.record(["bottom": .int(1), "leading": .int(-2)]), in: CGSize(width: 60, height: 40))
        XCTAssertEqual(one, [CGRect(x: 0, y: 39, width: 60, height: 1)])
        let beside = LoomBorderEdges.rects(.record(["top": .int(-5), "leading": .int(4)]), in: CGSize(width: 60, height: 40))
        XCTAssertEqual(beside, [CGRect(x: 0, y: 0, width: 4, height: 40)])
        let low = LoomBorderEdges.rects(.record(["top": .int(6), "bottom": .int(6), "leading": .int(1)]), in: CGSize(width: 60, height: 8))
        XCTAssertEqual(low?.last?.height, 0)
        XCTAssertNil(LoomBorderEdges.rects(.null, in: CGSize(width: 60, height: 40)))
    }
}
