import LoomCore
import LoomGame
import LoomGeometry
import LoomSIMD
import XCTest

final class GameCameraTests: XCTestCase {
    private func camera(_ value: Value, world: CGSize? = nil) -> (LoomGameCamera, LoomCameraRig) {
        var rig = LoomCameraRig()
        rig.boundsMin = .zero
        let camera = LoomGameCamera(value, world: world, rig: &rig)
        return (camera, rig)
    }

    func testAPlainCameraFollowsWithDefaults() {
        let (camera, rig) = camera("follow")
        XCTAssertEqual(camera.target, "")
        XCTAssertNil(camera.fixed)
        XCTAssertEqual(camera.zoom, 1)
        XCTAssertEqual([rig.smoothing, rig.lookAheadSmoothing, rig.shakeDecay], [0.15, 0.3, 1.6])
        XCTAssertEqual(rig.shakeAmplitude, SIMD3(10, 10, 0))
        XCTAssertNil(rig.boundsMin)
        XCTAssertEqual(self.camera("fixed").0.fixed, .zero)
    }

    func testSettingsAreReadAndLimited() {
        let (camera, rig) = camera(["case": "follow", "_0": "hero", "zoom": 20, "smoothing": -1, "deadZone": [-4, 6], "lookAhead": 30, "lookAheadSmoothing": 9,
                                    "shake": 900, "shakeDecay": 0, "bounds": [10, 20, 300, 400]])
        XCTAssertEqual(camera.target, "hero")
        XCTAssertEqual(camera.zoom, 8)
        XCTAssertEqual([rig.smoothing, rig.lookAheadSmoothing, rig.shakeDecay], [0, 5, 0.01])
        XCTAssertEqual(rig.deadZone, SIMD3(4, 6, 0))
        XCTAssertEqual(rig.lookAhead, SIMD3(30, 0, 0))
        XCTAssertEqual(rig.shakeAmplitude, SIMD3(400, 400, 0))
        XCTAssertEqual(rig.boundsMin, SIMD3(10, 20, 0))
        XCTAssertEqual(rig.boundsMax, SIMD3(310, 420, 0))
        XCTAssertEqual(self.camera(["lookAhead": [1, 2]]).1.lookAhead, SIMD3(1, 2, 0))
    }

    func testAFixedCameraNeedsAPointAndStaysInTheWorld() {
        let world = CGSize(width: 640, height: 480)
        let (camera, rig) = camera(["case": "fixed", "at": [600, 30_000], "bounds": [0, 0, 0, 5]], world: world)
        XCTAssertEqual(camera.fixed, SIMD2(600, 20_000))
        XCTAssertEqual(camera.boundsRect, SIMD4(0, 0, 640, 480))
        XCTAssertEqual(rig.boundsMax, SIMD3(640, 480, 0))
        XCTAssertEqual(self.camera(["case": "fixed", "_0": [3, 4]]).0.fixed, SIMD2(3, 4))
        XCTAssertEqual(self.camera(["case": "fixed", "at": [3]]).0.fixed, .zero)
        XCTAssertNil(self.camera(["case": "follow", "at": [3, 4]]).0.fixed)
    }

    func testTheViewTurnsScreenPointsIntoWorldPointsAndBack() {
        let view = LoomGameView(center: CGPoint(x: 600, y: 440), zoom: 2, size: CGSize(width: 100, height: 60))
        XCTAssertEqual(view.visible, CGRect(x: 575, y: 425, width: 50, height: 30))
        XCTAssertEqual(view.origin, CGPoint(x: 575, y: 425))
        XCTAssertEqual(view.offset, CGPoint(x: -1100, y: -820))
        XCTAssertEqual(view.content(.zero), view.origin)
        XCTAssertEqual(view.content(CGPoint(x: 50, y: 30)), view.center)
        XCTAssertEqual(view.shown(SIMD2(600, 440)), SIMD2(50, 30))
        XCTAssertEqual(view.shown(SIMD2(575, 425)), .zero)
        XCTAssertEqual(LoomGameView.snapped(CGPoint(x: 10.13, y: 5.1), zoom: 2, scale: 2), CGPoint(x: 10.25, y: 5))
    }
}
