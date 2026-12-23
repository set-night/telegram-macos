import XCTest
import LoomCore
import LoomGeometry
@testable import LoomUI

final class ChartTextCachePlanTests: XCTestCase {
    func testDifferentPixelSizesDoNotShareACacheKey() throws {
        let size = CGSize(width: 90, height: 15)
        let first = LoomChartTextCachePlan(size: 12, rounded: false, scale: 2)
        let second = LoomChartTextCachePlan(size: 12, rounded: false, scale: 2.04)
        XCTAssertEqual(first.pixelDimensions(layoutSize: size)?.width, 180)
        XCTAssertEqual(second.pixelDimensions(layoutSize: size)?.width, 184)
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first, LoomChartTextCachePlan(size: 12, rounded: true, scale: 2))
        XCTAssertNotEqual(first, LoomChartTextCachePlan(size: 12.04, rounded: false, scale: 2))
    }

    func testCacheHitPreservesWholePointLayoutAtFractionalScales() throws {
        for scale: CGFloat in [1, 1.01, 1.1, 1.25, 1.36, 1.5, 2, 2.04, 2.2, 3] {
            let plan = LoomChartTextCachePlan(size: 11, rounded: false, scale: scale)
            for icon in [false, true] {
                let layout = ChartAxisLabelLayout(textSize: CGSize(width: 22.75, height: 12.3), hasIcon: icon)
                let pixels = try XCTUnwrap(plan.pixelDimensions(layoutSize: layout.size))
                let pixelSize = CGSize(width: pixels.width, height: pixels.height)
                XCTAssertEqual(plan.layoutSize(pixelSize: pixelSize), layout.size, "scale \(scale)")
            }
        }
    }

    func testPixelDimensionsGuardOverflowAndNonFiniteValues() {
        let plan = LoomChartTextCachePlan(size: 12, rounded: false, scale: 2)
        XCTAssertEqual(LoomChartTextCachePlan(size: 12, rounded: true, scale: 0.5).scale, 1)
        XCTAssertEqual(LoomChartTextCachePlan(size: 12, rounded: true, scale: .infinity).scale, 1)
        let dims = plan.pixelDimensions(layoutSize: CGSize(width: 10.2, height: 5.1))
        XCTAssertEqual(dims?.width, 21)
        XCTAssertEqual(dims?.height, 11)
        XCTAssertNil(plan.pixelDimensions(layoutSize: CGSize(width: 0, height: 5)))
        XCTAssertNil(plan.pixelDimensions(layoutSize: CGSize(width: CGFloat.infinity, height: 5)))
        XCTAssertNil(plan.pixelDimensions(layoutSize: CGSize(width: CGFloat(Int.max) / 2, height: 5)))
    }

    func testBaselineAndEvictionThreshold() {
        XCTAssertEqual(LoomChartTextCachePlan.baselineY(ascent: 11.2), 12.5, accuracy: 1e-9)
        XCTAssertEqual(LoomChartTextCachePlan.baselineY(ascent: CGFloat.nan), 0.5, accuracy: 1e-9)
        XCTAssertFalse(LoomChartTextCachePlan.shouldEvict(count: 1023))
        XCTAssertTrue(LoomChartTextCachePlan.shouldEvict(count: 1024))
    }
}
