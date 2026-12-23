@testable import LoomDesktop
import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest

final class MatrixTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)

    private func screen(_ modifiers: String, state: String = "") throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile("""
        \(state)
        ZStack(alignment: .topLeading) { Rect().fill("#ff0000").frame(width: 100, height: 100)\(modifiers).id("box") }.fillWidth().fillHeight()
        """), title: "", size: size, state: [:])
        screen.clock.uptime = { 0 }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func local(_ screen: Screen, _ x: Double, _ y: Double) -> CGPoint? { screen.hit(CGPoint(x: x, y: y)) { $0.style.id == "box" }?.local }

    func testClicksFollowTheMatrix() throws {
        let moved = try screen(".transform(matrix: [1, 0, 0, 1, 40, 20])")
        XCTAssertEqual(local(moved, 50, 30), CGPoint(x: 10, y: 10))
        XCTAssertNil(local(moved, 30, 30))
        let small = try screen(".transform(matrix: [0.5, 0, 0, 0.5, 0, 0])")
        XCTAssertNil(local(small, 20, 50))
        XCTAssertEqual(local(small, 30, 50), CGPoint(x: 10, y: 50))
        let turned = try XCTUnwrap(local(try screen(".transform(matrix: [0, 1, -1, 0, 0, 0])"), 90, 50))
        XCTAssertEqual(turned.x, 50, accuracy: 1e-9)
        XCTAssertEqual(turned.y, 10, accuracy: 1e-9)
        XCTAssertNil(local(try screen(".transform(matrix: [0, 0, 0, 0, 0, 0])"), 50, 50))
        XCTAssertEqual(local(try screen(".transform(matrix: [1, 2, 3])"), 10, 10), CGPoint(x: 10, y: 10))
    }

    func testTheMatrixAppliesBeforeScaleAndOffset() throws {
        let screen = try screen(".transform(matrix: [1, 0, 0, 1, 10, 0]).scale(2).offset(x: 5)")
        XCTAssertEqual(local(screen, 100, 50), CGPoint(x: 62.5, y: 50))
    }
}
