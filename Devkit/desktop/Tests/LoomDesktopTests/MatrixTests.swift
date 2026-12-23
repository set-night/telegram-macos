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

    func testAFoldedCardIsSmallAndStraight() throws {
        let k = 0.19, turn = Double.pi / 3, depth = -1 / 650.0, a = -depth * 370 / 2, b = -depth * 232 / 2, sn = sin(turn), cn = cos(turn)
        let numbers = [k, 0, 0, 0, k * sn * a, k * cn + k * sn * b, k * sn, k * sn * depth, cn * a, -sn + cn * b, cn, cn * depth, 0, 0, 0, 1]
        let matrix = try XCTUnwrap(LoomTransform3D(matrix: .list(numbers.map { .double($0) })))
        let pose = PointerTilts.flat(matrix, size: CGSize(width: 370, height: 232), anchor: CGPoint(x: 0.5, y: 0.5))
        XCTAssertTrue(pose.isStraight)
        let rect = pose.bounds(CGRect(x: 0, y: 0, width: 370, height: 232))
        XCTAssertEqual(rect.width, 370 * 0.19, accuracy: 2)
        XCTAssertLessThan(rect.height, 232 * 0.19)
        XCTAssertGreaterThan(rect.height, 232 * 0.08)
    }

    func testAStretchedBubbleStaysStraightAndATurnedOneTurns() throws {
        let square = CGSize(width: 100, height: 100), center = CGPoint(x: 0.5, y: 0.5)
        let stretched = PointerTilts.flat(LoomTransform3D(affine: LoomTransform(a: 1.1, b: 0.1, c: 0.1, d: 1, tx: 0, ty: 0)), size: square, anchor: center)
        XCTAssertTrue(stretched.isStraight)
        XCTAssertEqual(stretched.apply(50, 50).x, 50, accuracy: 1e-9)
        let turned = PointerTilts.flat(LoomTransform3D(affine: LoomTransform(a: 0.8, b: 0.6, c: -0.6, d: 0.8, tx: 0, ty: 0)), size: square, anchor: center)
        XCTAssertEqual(turned.b, 0.6, accuracy: 1e-9)
        XCTAssertEqual(turned.c, -0.6, accuracy: 1e-9)
    }

    func testTheMatrixAnimates() throws {
        let one = LoomTransform3D.identity, two = LoomTransform3D(affine: LoomTransform(a: 3, b: 0, c: 0, d: 1, tx: 10, ty: 0))
        XCTAssertEqual(one.blended(two, 0.5), LoomTransform3D(affine: LoomTransform(a: 2, b: 0, c: 0, d: 1, tx: 5, ty: 0)))
    }
}
