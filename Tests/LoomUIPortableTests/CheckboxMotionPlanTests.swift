import XCTest
import LoomCore
import LoomGeometry

final class CheckboxMotionPlanTests: XCTestCase {
    func testHiddenTransformScalesAroundPivot() {
        let centered = LoomCheckboxMotionPlan.hiddenTransform(pivot: .zero)
        XCTAssertEqual(centered.m11, 0.2, accuracy: 1e-9)
        XCTAssertEqual(centered.m22, 0.2, accuracy: 1e-9)
        XCTAssertEqual(centered.m33, 1, accuracy: 1e-9)
        XCTAssertEqual(centered.m41, 0, accuracy: 1e-9)
        XCTAssertEqual(centered.m42, 0, accuracy: 1e-9)

        let shifted = LoomCheckboxMotionPlan.hiddenTransform(pivot: CGPoint(x: 10, y: -5))
        XCTAssertEqual(shifted.m11, 0.2, accuracy: 1e-9)
        XCTAssertEqual(shifted.m22, 0.2, accuracy: 1e-9)
        XCTAssertEqual(shifted.m41, 8, accuracy: 1e-9)
        XCTAssertEqual(shifted.m42, -4, accuracy: 1e-9)
    }

    func testPivotSnapsDownToBackingPixelGrid() {
        let odd = LoomCheckboxMotionPlan.pivot(imageSize: CGSize(width: 21, height: 19), scale: 2)
        XCTAssertEqual(odd.x, 0, accuracy: 1e-9)
        XCTAssertEqual(odd.y, 0, accuracy: 1e-9)

        let fractional = LoomCheckboxMotionPlan.pivot(imageSize: CGSize(width: 20.5, height: 20.5), scale: 2)
        XCTAssertEqual(fractional.x, -0.25, accuracy: 1e-9)
        XCTAssertEqual(fractional.y, -0.25, accuracy: 1e-9)

        XCTAssertEqual(LoomCheckboxMotionPlan.pivot(imageSize: CGSize(width: 20, height: 20), scale: 0), .zero)
        XCTAssertEqual(LoomCheckboxMotionPlan.pivot(imageSize: CGSize(width: CGFloat.nan, height: 20), scale: 2), .zero)
    }

    func testSpringSpeedAndCacheThreshold() {
        XCTAssertEqual(LoomCheckboxMotionPlan.springSpeed(settlingDuration: 0.6), 2, accuracy: 1e-6)
        XCTAssertEqual(LoomCheckboxMotionPlan.springSpeed(settlingDuration: 0), 1, accuracy: 1e-6)
        XCTAssertFalse(LoomCheckboxMotionPlan.shouldResetCache(currentCount: 15))
        XCTAssertTrue(LoomCheckboxMotionPlan.shouldResetCache(currentCount: 16))
    }

    func testAMarkAppearsAtOnceWithItsScreenAndMovesLater() {
        var timeline = LoomCheckboxTimeline()
        timeline.select(true, at: 5)
        XCTAssertFalse(timeline.isRunning(at: 5))
        XCTAssertEqual(timeline.pose(at: 5), .init(opacity: 1, scale: 1))
        timeline.select(false, at: 6)
        XCTAssertEqual(timeline.pose(at: 6), .init(opacity: 1, scale: 1))
        let fade = LoomCurve(kind: .timing("easeOut"), duration: 0.2, delay: 0)
        XCTAssertEqual(timeline.pose(at: 6.1).opacity, 1 - fade.progress(at: 0.1), accuracy: 1e-9)
        let spring = LoomCurve(kind: .spring(mass: 5, stiffness: 900, damping: 88, springDuration: LoomCurve.settling(mass: 5, stiffness: 900, damping: 88)), duration: 0.3, delay: 0)
        XCTAssertEqual(timeline.pose(at: 6.1).scale, 1 - 0.8 * spring.progress(at: 0.1), accuracy: 1e-9)
        XCTAssertTrue(timeline.isRunning(at: 6.25))
        XCTAssertEqual(timeline.pose(at: 6.25).opacity, 0)
        XCTAssertFalse(timeline.isRunning(at: 6.3))
        XCTAssertEqual(timeline.pose(at: 6.3), .init(opacity: 0, scale: 0.2))
    }

    func testAChangeMidwayStartsFromWhatIsShown() {
        var random = SystemRandomNumberGenerator()
        for _ in 0 ..< 300 {
            var timeline = LoomCheckboxTimeline(), time = 0.0, on = false
            timeline.select(on, at: time)
            for _ in 0 ..< 40 {
                time += Double.random(in: 0 ... 0.4, using: &random)
                let before = timeline.pose(at: time)
                if Bool.random(using: &random) { on.toggle() }
                timeline.select(on, at: time)
                let after = timeline.pose(at: time)
                XCTAssertEqual(after.opacity, before.opacity, accuracy: 1e-9)
                XCTAssertEqual(after.scale, before.scale, accuracy: 1e-9)
                XCTAssertTrue((0 ... 1).contains(after.opacity))
                XCTAssertEqual(timeline.pose(at: time + 0.301), .init(opacity: on ? 1 : 0, scale: on ? 1 : 0.2))
            }
        }
    }
}
