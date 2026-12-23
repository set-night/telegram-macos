import XCTest
@testable import LockdownDialogs

final class ConfirmationWithoutParticlesTests: XCTestCase {
    func testConfirmationStaysUsableWithoutDrawingParticles() {
        AlertsTestTheme.installIfNeeded()
        let slider = ConfirmationSlider()
        var landed: [CGFloat] = []
        slider.slide(to: 1, duration: 0.3) { landed.append(1) }
        slider.slide(to: 0, duration: 0.36) { landed.append(0) }
        XCTAssertEqual(landed, [1, 0])
        XCTAssertNotNil(slider.layer(for: "lockdownConfirm:particles"))
        XCTAssertNotNil(slider.layer(for: "lockdownConfirm:ash"))

        let session = LockdownConfirmationSession { _ in }
        var results: [Bool] = []
        let cancelling = LockdownConfirmationSession { results.append($0) }
        cancelling.finish(.bool(false))
        cancelling.finish(.bool(true))
        cancelling.close()
        XCTAssertEqual(results, [false])
        var confirmed: [Bool] = []
        let confirming = LockdownConfirmationSession { confirmed.append($0) }
        confirming.finish(.bool(true))
        confirming.close()
        XCTAssertEqual(confirmed, [true])
        session.close()
    }
}
