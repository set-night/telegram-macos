@testable import LoomCore
import LoomGeometry
@testable import LoomUI
import XCTest

final class CaptureShieldTests: XCTestCase {
    private func shield(_ protected: Bool = true, attached: Bool = false, pending: Bool = false, spare: Bool = false, available: Bool = true, onScreen: Bool = false) -> LoomCaptureShield {
        LoomCaptureShield(protected: protected, attached: attached, pending: pending, spare: spare, available: available, onScreen: onScreen)
    }

    func testAnUnprotectedViewAsksForNothing() {
        func fail() -> Bool { XCTFail("asked without need"); return true }
        XCTAssertEqual(LoomCaptureShield(protected: false, attached: fail(), pending: fail(), spare: fail(), available: fail(), onScreen: fail()), .off)
        XCTAssertEqual(LoomCaptureShield(protected: true, attached: true, pending: fail(), spare: fail(), available: fail(), onScreen: fail()), .attached)
        XCTAssertEqual(LoomCaptureShield(protected: true, attached: false, pending: true, spare: fail(), available: fail(), onScreen: fail()), .pending)
        XCTAssertEqual(LoomCaptureShield(protected: true, attached: false, pending: false, spare: true, available: fail(), onScreen: fail()), .spare)
    }

    func testAMaskIsRequestedOnceAndASpareOneIsPreferred() {
        XCTAssertEqual(shield(attached: true, pending: true, spare: true), .attached)
        XCTAssertEqual(shield(pending: true, spare: true), .pending)
        XCTAssertEqual(shield(spare: true), .spare)
        XCTAssertEqual(shield(available: false), .off)
    }

    func testAViewThatWasNeverShownStaysHiddenUntilItsMaskIsThere() {
        XCTAssertEqual(shield(onScreen: false), .request(hidesUntilReady: true))
        XCTAssertEqual(shield(onScreen: true), .request(hidesUntilReady: false))
    }

    func testAProtectedViewGoesThroughRequestDeliveryAndReuse() {
        var spares = LoomSpareMasks<Int>(limit: 1)
        var mask: Int?, waiting = false
        func step(_ protected: Bool) -> LoomCaptureShield {
            shield(protected, attached: mask != nil, pending: waiting, spare: !spares.isEmpty)
        }
        XCTAssertEqual(step(true), .request(hidesUntilReady: true))
        waiting = true
        XCTAssertEqual(step(true), .pending)
        (waiting, mask) = (false, 7)
        XCTAssertEqual(step(true), .attached)
        XCTAssertEqual(step(false), .off)
        spares.keep(7)
        mask = nil
        XCTAssertEqual(step(true), .spare)
        mask = spares.take()
        XCTAssertEqual(mask, 7)
        XCTAssertEqual(step(true), .attached)
    }

    func testTheProtectedAreaCoversAMovingViewAndKeepsItsContentInPlace() {
        let bounds = CGRect(x: 10, y: 20, width: 100, height: 40)
        let still = LoomCaptureShield.area(bounds, moving: nil)
        XCTAssertEqual(still.frame, bounds)
        XCTAssertEqual(still.content, CGRect(x: 0, y: 0, width: 100, height: 40))

        let shrinking = LoomCaptureShield.area(bounds, moving: CGRect(x: 4, y: 5, width: 200, height: 30))
        XCTAssertEqual(shrinking.frame, CGRect(x: 4, y: 5, width: 200, height: 55))
        XCTAssertEqual(shrinking.content, CGRect(x: 6, y: 15, width: 100, height: 40))

        let growing = LoomCaptureShield.area(bounds, moving: CGRect(x: 20, y: 25, width: 10, height: 10))
        XCTAssertEqual(growing.frame, bounds)
        XCTAssertEqual(growing.content.origin, .zero)
    }

    func testARoundedClipInsideTheMaskStaysWhereTheViewIs() {
        let content = LoomCaptureShield.content(CGRect(x: 0, y: 3, width: 40, height: 20), in: CGRect(x: -5, y: -7, width: 60, height: 50))
        XCTAssertEqual(content, CGRect(x: 5, y: 10, width: 40, height: 20))
    }

    func testAMaskArrivesOnlyForTheCurrentRequestOfALiveElement() {
        var element: Element? = Element(node: 0, kind: .rect, scope: .empty)
        let request = LoomCaptureRequest(element: element!)
        XCTAssertTrue(request.receiver(current: request) === element)
        XCTAssertNil(request.receiver(current: nil))
        XCTAssertNil(request.receiver(current: LoomCaptureRequest(element: element!)))
        let next = Element(node: 1, kind: .rect, scope: .empty)
        request.element = next
        XCTAssertTrue(request.receiver(current: request) === next)
        request.element = element
        element = nil
        XCTAssertNil(request.receiver(current: request))
    }

    func testOnlySoManySpareMasksAreKept() {
        var spares = LoomSpareMasks<Int>(limit: 2)
        XCTAssertTrue(spares.isEmpty)
        XCTAssertNil(spares.take())
        XCTAssertTrue(spares.keep(1))
        XCTAssertTrue(spares.keep(2))
        XCTAssertFalse(spares.keep(3))
        XCTAssertEqual(spares.take(), 2)
        XCTAssertTrue(spares.keep(4))
        XCTAssertEqual([spares.take(), spares.take(), spares.take()], [4, 1, nil])
        XCTAssertTrue(spares.isEmpty)
    }
}
