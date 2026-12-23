import Foundation
@testable import LoomCore
import XCTest

final class DropShadowTests: XCTestCase {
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
}
