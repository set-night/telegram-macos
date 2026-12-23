import Foundation
import LoomCore
import XCTest

final class GlassProgramPixelsTests: XCTestCase {
    func testLensPixelsTurnFromBlueFirstToRedFirst() throws {
        let content = try XCTUnwrap(GlassProgramContent(bgra: Data([1, 2, 3, 4, 5, 6, 7, 8, 9]), width: 2, height: 1, rect: [1, 2, 3, 4]))
        XCTAssertEqual(content.rgba, [3, 2, 1, 4, 7, 6, 5, 8])
        XCTAssertEqual([content.width, content.height], [2, 1])
        XCTAssertEqual(content.rect, [1, 2, 3, 4])
        XCTAssertNil(GlassProgramContent(bgra: Data(count: 7), width: 2, height: 1, rect: []))
    }

    func testCoverageNeedsEveryPixel() {
        XCTAssertEqual(GlassProgramPixels.leading(2, of: Data([7, 8, 9])), [7, 8])
        XCTAssertNil(GlassProgramPixels.leading(4, of: Data([7, 8, 9])))
    }

    func testAGroupIsDrawnWholeOrNotAtAll() throws {
        let element = MetalGlassElement(frame: [0, 0, 10, 10], cornerRadius: 4)
        let group: [(rounded: MetalGlassElement?, rect: [Double])] = [(element, [0, 0, 1, 1]), (nil, [0, 0, 2, 2]), (element, [0, 0, 3, 3])]
        var asked: [Int] = []
        let members = try XCTUnwrap(GlassProgramMember.all(group) { index in
            asked.append(index)
            return GlassProgramOutline(steps: [.close], box: [0, 0, 5, 5], rect: [0, 0, 2, 2])
        })
        XCTAssertEqual(asked, [1])
        XCTAssertEqual(members.map(\.rect), [[0, 0, 1, 1], [0, 0, 2, 2], [0, 0, 3, 3]])
        guard case .rounded = members[0], case .path = members[1], case .rounded = members[2] else { return XCTFail("the kinds changed") }
        XCTAssertNil(GlassProgramMember.all(group) { _ in nil })
    }
}
