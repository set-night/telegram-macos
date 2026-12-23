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

    func testTheMatrixAppliesBeforeRotationAndAroundTheAnchor() throws {
        let turned = try XCTUnwrap(local(try screen(".transform(matrix: [1, 0, 0, 1, 10, 0]).rotation(90)"), 70, 80))
        XCTAssertEqual(turned.x, 70, accuracy: 1e-9)
        XCTAssertEqual(turned.y, 30, accuracy: 1e-9)
        XCTAssertEqual(local(try screen(".transform(matrix: [0.5, 0, 0, 0.5, 0, 0]).anchor(.topLeading)"), 10, 20), CGPoint(x: 20, y: 40))
    }

    func testTheMatrixAppliesBeforeATurnInSpace() throws {
        let matrix = ".transform(matrix: [1, 0, 0, 1, 10, 0])"
        let turned = try XCTUnwrap(local(try screen(matrix + ".rotation3D(60, perspective: 0)"), 60, 40))
        XCTAssertEqual(turned.x, 60, accuracy: 1e-9)
        XCTAssertEqual(turned.y, 40, accuracy: 1e-9)
        XCTAssertNil(local(try screen(matrix + ".rotation3D(180).backface(false)"), 50, 50))
        XCTAssertNotNil(local(try screen(".transform(matrix: [-1, 0, 0, 1, 0, 0]).backface(false)"), 50, 50))
    }

    func testAPaddedImageUsesTheAnchorOfItsPicture() throws {
        func pose(_ modifiers: String) throws -> Affine {
            let document = try LoomCompiler.compile("ZStack(alignment: .topLeading) { Image(\"face\").frame(width: 80, height: 60).padding(leading: 30, top: 10)\(modifiers).id(\"box\") }.fillWidth().fillHeight()")
            let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil)), session = LoomLayoutSession(document: document, measurer: type)
            func find(_ e: Element) -> Element? { e.style.id == "box" ? e : e.children.lazy.compactMap(find).first }
            return Painter.pose(try XCTUnwrap(find(session.layout(in: size))))
        }
        for (matrix, same) in [("0.5, 0, 0, 0.5, 0, 0", ".scale(0.5)"), ("0, 1, -1, 0, 0, 0", ".rotation(90)"), ("1, 0, 0, 1, 7, 9", ".offset(x: 7, y: 9)")] {
            let a = try pose(".transform(matrix: [\(matrix)])"), b = try pose(same)
            for (x, y) in [(a.a, b.a), (a.b, b.b), (a.c, b.c), (a.d, b.d), (a.tx, b.tx), (a.ty, b.ty)] { XCTAssertEqual(x, y, accuracy: 1e-9, same) }
        }
    }

    func testAMirroredTurnKeepsItsSize() throws {
        let swapped = try XCTUnwrap(local(try screen(".transform(matrix: [0, 1, 1, 0, 0, 0])"), 20, 70))
        XCTAssertEqual(swapped.x, 70, accuracy: 1e-9)
        XCTAssertEqual(swapped.y, 20, accuracy: 1e-9)
        let square = CGSize(width: 100, height: 100), center = CGPoint(x: 0.5, y: 0.5)
        for degrees in stride(from: 0.0, to: 360, by: 1) {
            let turn = degrees * .pi / 180, sine = sin(turn), cosine = cos(turn)
            for (x, y) in [(1.3, 0.8), (-1.3, 0.8), (1.3, -0.8)] {
                let pose = LoomTransform3D(affine: LoomTransform(a: x * cosine, b: x * sine, c: -y * sine, d: y * cosine, tx: 0, ty: 0)).flat(square, anchor: center)
                for (value, expected) in [(pose.a, x * cosine), (pose.b, x * sine), (pose.c, -y * sine), (pose.d, y * cosine)] { XCTAssertEqual(value, expected, accuracy: 1e-9, "\(degrees)") }
            }
        }
    }

    func testAViewBehindTheEyeTakesNoClicks() throws {
        XCTAssertNil(local(try screen(".transform(matrix: [1, 0, 0, -0.03, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])"), 50, 50))
        XCTAssertNotNil(local(try screen(".transform(matrix: [1, 0, 0, -0.003, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])"), 50, 50))
    }

    func testAFoldedCardIsSmallAndStraight() throws {
        let k = 0.19, turn = Double.pi / 3, depth = -1 / 650.0, a = -depth * 370 / 2, b = -depth * 232 / 2, sn = sin(turn), cn = cos(turn)
        let numbers = [k, 0, 0, 0, k * sn * a, k * cn + k * sn * b, k * sn, k * sn * depth, cn * a, -sn + cn * b, cn, cn * depth, 0, 0, 0, 1]
        let matrix = try XCTUnwrap(LoomTransform3D(matrix: .list(numbers.map { .double($0) })))
        let pose = matrix.flat(CGSize(width: 370, height: 232), anchor: CGPoint(x: 0.5, y: 0.5))
        XCTAssertTrue(pose.isStraight)
        let rect = pose.bounds(CGRect(x: 0, y: 0, width: 370, height: 232))
        XCTAssertEqual(rect.width, 370 * 0.19, accuracy: 2)
        XCTAssertLessThan(rect.height, 232 * 0.19)
        XCTAssertGreaterThan(rect.height, 232 * 0.08)
    }

    func testAStretchedBubbleStaysStraightAndATurnedOneTurns() throws {
        let square = CGSize(width: 100, height: 100), center = CGPoint(x: 0.5, y: 0.5)
        let stretched = LoomTransform3D(affine: LoomTransform(a: 1.1, b: 0.1, c: 0.1, d: 1, tx: 0, ty: 0)).flat(square, anchor: center)
        XCTAssertTrue(stretched.isStraight)
        XCTAssertEqual(stretched.apply(50, 50).x, 50, accuracy: 1e-9)
        let turned = LoomTransform3D(affine: LoomTransform(a: 0.8, b: 0.6, c: -0.6, d: 0.8, tx: 0, ty: 0)).flat(square, anchor: center)
        XCTAssertEqual(turned.b, 0.6, accuracy: 1e-9)
        XCTAssertEqual(turned.c, -0.6, accuracy: 1e-9)
    }

    func testTheMatrixFollowsTheAnimation() throws {
        let document = try LoomCompiler.compile("""
        state on = false
        ZStack(alignment: .topLeading) { Rect().frame(width: 100, height: 100).transform(matrix: on ? [3, 0, 0, 1, 10, 0] : [1, 0, 0, 1, 0, 0]).animation(duration: 1, curve: "linear").id("box") }.fillWidth().fillHeight()
        """)
        let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
        let painter = Painter(type: type, images: images, document: document), session = LoomLayoutSession(document: document, measurer: type)
        func matrix(at time: Double) throws -> LoomTransform3D? {
            func find(_ e: Element) -> Element? { e.style.id == "box" ? e : e.children.lazy.compactMap(find).first }
            let root = session.layout(in: size)
            painter.time = time
            _ = painter.paint(root, size: size, background: Ink(1, 1, 1))
            return painter.shown(try XCTUnwrap(find(root))).look.turn.matrix
        }
        XCTAssertEqual(try matrix(at: 0), .identity)
        session.runtime.set("on", .bool(true))
        XCTAssertEqual(try matrix(at: 1), .identity)
        XCTAssertEqual(try matrix(at: 1.5), LoomTransform3D(affine: LoomTransform(a: 2, b: 0, c: 0, d: 1, tx: 5, ty: 0)))
        XCTAssertEqual(try matrix(at: 2), LoomTransform3D(affine: LoomTransform(a: 3, b: 0, c: 0, d: 1, tx: 10, ty: 0)))
    }
}
