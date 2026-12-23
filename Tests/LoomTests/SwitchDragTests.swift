import LoomCore
import XCTest

final class SwitchDragTests: XCTestCase {
    private func drag(_ dx: CGFloat, dy: CGFloat = 0, from on: Bool = false, mirrored: Bool = false, unit: CGFloat = 1) -> LoomSwitchDrag {
        var drag = LoomSwitchDrag(isOn: on, at: CGPoint(x: 10, y: 10))
        drag.move(to: CGPoint(x: 10 + dx, y: 10 + dy), mirrored: mirrored, unit: unit)
        return drag
    }

    func testTheKnobChangesSidesPastTheMiddle() {
        XCTAssertFalse(drag(7).isOn)
        XCTAssertTrue(drag(7.1).isOn)
        XCTAssertTrue(drag(-7, from: true).isOn)
        XCTAssertFalse(drag(-7.1, from: true).isOn)
        XCTAssertFalse(drag(14, unit: 2).isOn)
        XCTAssertTrue(drag(-10, mirrored: true).isOn)
        XCTAssertFalse(drag(10, mirrored: true).isOn)
    }

    func testAMovementUnderThreePointsIsNoDrag() {
        XCTAssertFalse(drag(2.9).isDragged)
        XCTAssertEqual(drag(2.9).offset, 0)
        XCTAssertTrue(drag(3).isDragged)
        XCTAssertTrue(drag(0, dy: 3).isDragged)
        var back = drag(20)
        back.move(to: back.start, unit: 1)
        XCTAssertTrue(back.isDragged)
        XCTAssertFalse(back.isOn)
        XCTAssertEqual(back.offset, 0)
    }

    func testTheKnobGivesALittleAroundItsSides() {
        XCTAssertEqual(drag(6).offset, 2, accuracy: 1e-9)
        XCTAssertEqual(drag(20).offset, 2, accuracy: 1e-9)
        XCTAssertEqual(drag(8).offset, -2, accuracy: 1e-9)
        XCTAssertEqual(drag(-1000).offset, -3, accuracy: 0.01)
        XCTAssertEqual(drag(5, unit: 0).offset, 0)
    }
}
