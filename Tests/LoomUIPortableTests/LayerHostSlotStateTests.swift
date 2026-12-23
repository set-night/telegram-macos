import Foundation
import LoomCore
import XCTest
@testable import LoomUI

final class LayerHostSlotStateTests: XCTestCase {
    private func state(_ plane: LoomLayerHostPlane) -> LoomLayerHostSlotState { LoomLayerHostSlotState(plane: plane, name: "slot") }

    func testOnlyChangesAreReported() {
        var slot = state(.content)
        XCTAssertFalse(slot.setScale(0))
        XCTAssertTrue(slot.setScale(2))
        XCTAssertFalse(slot.setScale(2))
        XCTAssertEqual(slot.scale, 2)
        XCTAssertFalse(slot.setShown(false))
        XCTAssertTrue(slot.setShown(true))
        XCTAssertFalse(slot.setShown(true))
        XCTAssertTrue(slot.isShown)
        XCTAssertFalse(slot.setHostFrame(nil))
        XCTAssertTrue(slot.setHostFrame(.zero))
        XCTAssertFalse(slot.setHostFrame(.zero))
        XCTAssertTrue(slot.setHostFrame(nil))
    }

    func testAHostAttachedLaterTakesAKnownScale() {
        for plane in [LoomLayerHostPlane.content, .foreground, .pointer] {
            var slot = state(plane)
            XCTAssertNil(slot.scaleForNewHost)
            _ = slot.setScale(2)
            XCTAssertEqual(slot.scaleForNewHost, plane == .pointer ? nil : 2)
            XCTAssertEqual(slot.sharesScale, plane != .pointer)
            XCTAssertEqual(slot.leadsForeground, plane == .foreground)
        }
    }

    func testContentFillsTheSlotUnlessTheHostHasItsOwnFrame() {
        let size = CGSize(width: 40, height: 30), frame = CGRect(x: 5, y: 6, width: 20, height: 10)
        var slot = state(.content)
        XCTAssertEqual(slot.mount(in: size), .content(CGRect(x: 0, y: 0, width: 40, height: 30)))
        _ = slot.setHostFrame(frame)
        XCTAssertEqual(slot.mount(in: size), .content(frame))
        XCTAssertEqual(state(.foreground).mount(in: size), .foreground)
        XCTAssertEqual(state(.pointer).mount(in: size), LoomLayerHostSlotState.Mount.none)
    }

    func testHandlersGetTheSlotThePointThenTheExtrasAndTheTime() {
        let slot = state(.content), point = CGPoint(x: 3, y: 4)
        XCTAssertEqual(slot.arguments(at: point), [.string("slot"), .double(3), .double(4)])
        XCTAssertEqual(slot.arguments(at: point, [.string("press")], time: 9), [.string("slot"), .double(3), .double(4), .string("press"), .double(9)])
    }
}
