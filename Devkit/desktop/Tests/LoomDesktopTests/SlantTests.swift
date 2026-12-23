@testable import LoomDesktop
import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest

final class SlantTests: XCTestCase {
    private let slant = Affine(a: 1, b: 0.25, c: 0.5, d: 1, tx: 40, ty: 30)

    private func canvas(_ t: Affine) -> Canvas {
        var canvas = Canvas()
        canvas.t = t
        canvas.slant = Slant()
        return canvas
    }

    private func area(_ shape: [Spot]) -> Double {
        zip(shape, shape.dropFirst() + shape.prefix(1)).reduce(0) { $0 + Contour.cross($1.0, $1.1) } / 2
    }

    private func covers(_ shapes: [[Spot]], _ x: Double, _ y: Double) -> Bool {
        shapes.contains { shape in
            zip(shape, shape.dropFirst() + shape.prefix(1)).allSatisfy { Contour.cross($1 - $0, Spot(x, y) - $0) >= -1e-9 }
        }
    }

    private func shot(_ body: String) throws -> Data {
        let size = CGSize(width: 160, height: 140)
        let source = "ZStack(alignment: .topLeading) { \(body) }.fillWidth().fillHeight()"
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["slant.loom", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    func testASlantedBoxIsDrawnAsItsParallelogram() throws {
        let matrix = ".transform(matrix: [1, 0.25, 0.5, 1, 40, 40])", path = ".contentMode(\"original\").frame(width: 160, height: 140)"
        let box = "Rect().frame(width: 64, height: 64)", outline = "M24 32 L88 48 L120 112 L56 96 Z"
        let filled = try shot("\(box).fill(\"#ff0000\")\(matrix)")
        XCTAssertEqual(filled, try shot("Path(\"\(outline)\").fill(\"#ff0000\")\(path)"))
        XCTAssertNotEqual(filled, try shot("\(box).fill(\"#ff0000\").offset(x: 40, y: 40)"))
        XCTAssertEqual(try shot("\(box).border(\"#ff0000\", 4)\(matrix)"), try shot("Path(\"\(outline) M30 37 L86 51 L114 107 L58 93 Z\").fill(\"#ff0000\").fillRule(\"evenOdd\")\(path)"))
        let clipped = "ZStack(alignment: .topLeading) { Rect().fill(\"#ff0000\").frame(width: 90, height: 90) }.frame(width: 64, height: 64, alignment: .topLeading).clip()\(matrix)"
        XCTAssertEqual(try shot(clipped), filled)
    }

    func testGradientKeyframesAreDrawnSlanted() throws {
        let base = ##".gradient(colors: ["#ffffff", "#ffffff", "#ffffff"], angle: 90)"##
        let tracks = ##".keyframes(gradientColors: [["#ff0000", "#00ff00", "#0000ff"], ["#0000ff", "#00ff00", "#ff0000"]], gradientStops: [[0, 0, 1], [0, 0.5, 1]], duration: 1, curve: "linear").scrub(by: 0.5)"##
        let middle = ##".gradient(colors: ["#800080", "#00ff00", "#800080"], stops: [0, 0.25, 1], angle: 90)"##
        func box(_ fill: String) throws -> Data {
            try shot("Rect().frame(width: 64, height: 64)\(fill).transform(matrix: [1, 0.25, 0.5, 1, 40, 40])")
        }
        let animated = try box(base + tracks)
        XCTAssertEqual(animated, try box(middle))
        XCTAssertNotEqual(animated, try box(base))
    }

    func testASlantedStrokeKeepsItsTrimAndDashPhase() throws {
        func line(_ data: String, _ style: String = "") throws -> Data {
            try shot("Path(\"\(data)\").fill(\"clear\").border(\"#ff0000\", 4).contentMode(\"original\")\(style).frame(width: 64, height: 64).transform(matrix: [1, 0.25, 0.5, 1, 40, 40])")
        }
        let whole = try line("M0 32 L64 32"), dashes = ".dash([16, 16]).keyframes(lineDashPhase: [0, 32], duration: 1, curve: \"linear\").scrub(by: 0.5)"
        XCTAssertNotEqual(whole, try line("M16 32 L48 32"))
        XCTAssertEqual(try line("M0 32 L64 32", ".stroke(start: 0.25, end: 0.75)"), try line("M16 32 L48 32"))
        XCTAssertEqual(try line("M0 32 L64 32", dashes), try line("M16 32 L32 32 M48 32 L64 32"))
    }

    func testARadialGradientKeepsTheRoundCornersAtRest() throws {
        let gradient = ".gradient(colors: [\"#ff0000\", \"#ff0000\"], type: \"radial\", start: [0.5, 0.5], end: [1, 1])"
        func bubble(_ fill: String, _ matrix: String) throws -> Data {
            try shot("ZStack { Rect()\(fill).frame(width: 80, height: 80) }.frame(width: 80, height: 80).cornerRadius(40).clip()\(matrix)")
        }
        let matrix = ".transform(matrix: [1, 0, 0, 1, 20, 20])"
        XCTAssertNotEqual(try bubble(gradient, matrix), try shot("Rect()\(gradient).frame(width: 80, height: 80)\(matrix)"))
    }

    func testClicksFollowTheExactMatrix() throws {
        let source = "ZStack(alignment: .topLeading) { ZStack(alignment: .topLeading) { Rect().fill(\"#ff0000\").frame(width: 100, height: 100).transform(matrix: [1, 0.25, 0.5, 1, 0, 0]).id(\"box\") }.frame(width: 100, height: 100).rotation(90) }.fillWidth().fillHeight()"
        let size = CGSize(width: 300, height: 300), screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.clock.uptime = { 0 }
        screen.frame(size, scale: 1, time: 0)
        let pose = Affine.translation(-50, -50).then(Affine(a: 1, b: 0.25, c: 0.5, d: 1)).then(.rotation(.pi / 2)).then(.translation(50, 50))
        for (x, y) in [(5.0, 5.0), (95, 5), (50, 50), (5, 95), (95, 95)] {
            let hit = try XCTUnwrap(screen.hit(pose.apply(CGPoint(x: x, y: y))) { $0.style.id == "box" }).local
            XCTAssertEqual(Double(hit.x), x, accuracy: 1e-9)
            XCTAssertEqual(Double(hit.y), y, accuracy: 1e-9)
        }
        for (x, y) in [(-5.0, 50.0), (105, 50), (50, -5), (50, 105)] {
            XCTAssertNil(screen.hit(pose.apply(CGPoint(x: x, y: y))) { $0.style.id == "box" })
        }
    }

    func testAMatrixWithoutInverseTakesNoClicks() throws {
        let source = "ZStack(alignment: .topLeading) { Rect().fill(\"#ff0000\").frame(width: 100, height: 100).transform(matrix: [1, 1, 1, 1, 0, 0]).id(\"box\") }.fillWidth().fillHeight()"
        let size = CGSize(width: 200, height: 200), screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.clock.uptime = { 0 }
        screen.frame(size, scale: 1, time: 0)
        XCTAssertNil(screen.hit(CGPoint(x: 50, y: 50)) { $0.style.id == "box" })
    }

    func testOnlyAPlaneMatrixIsExact() throws {
        let size = CGSize(width: 80, height: 40), anchor = CGPoint(x: 0.5, y: 0.5)
        let plane = LoomTransform3D(affine: LoomTransform(a: 1, b: 0.25, c: 0.5, d: 1, tx: 0, ty: 0))
        XCTAssertTrue(plane.isFlat)
        let pose = plane.pose(size, anchor: anchor)
        XCTAssertEqual([pose.a, pose.b, pose.c, pose.d], [1, 0.25, 0.5, 1])
        XCTAssertEqual(pose.apply(CGPoint(x: 40, y: 20)), CGPoint(x: 40, y: 20))
        let far = try XCTUnwrap(LoomTransform3D(matrix: .list([1, 0.25, 0, -0.001, 0.5, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1].map { .double($0) })))
        XCTAssertFalse(far.isFlat)
        let near = far.pose(size, anchor: anchor), flat = far.flat(size, anchor: anchor)
        XCTAssertEqual([near.a, near.b, near.c, near.d, near.tx, near.ty], [flat.a, flat.b, flat.c, flat.d, flat.tx, flat.ty])
    }

    func testRoundedCornersKeepTheAreaOfTheMatrix() {
        let rect = CGRect(x: 10, y: 5, width: 60, height: 40), own = area(Contour.rectangle(rect, Radii(12), scale: 40))
        XCTAssertEqual(own, 60 * 40 - (4 - .pi) * 144, accuracy: 0.2)
        for t in [slant, Affine(a: -1, b: 0.25, c: 0.5, d: 1), Affine(a: 1.25, d: 0.9)] {
            XCTAssertEqual(area(canvas(t).outlined(rect, Radii(12))), own * t.magnitude * t.magnitude, accuracy: 3)
        }
    }

    func testAStretchedScrollViewStaysFlat() {
        let size = CGSize(width: 160, height: 100), stretched = Affine(a: 1.25, d: 0.9)
        var plain = Canvas()
        plain.t = stretched
        XCTAssertNotNil(ScrollBend(size, plain, []))
        XCTAssertNil(ScrollBend(size, canvas(stretched), []))
    }

    func testAChildIsCutByTheSlantedRoundCorners() throws {
        let rect = CGRect(x: 0, y: 0, width: 80, height: 60)
        var inner = canvas(slant)
        inner.narrow(to: rect, Radii(20))
        let hull = try XCTUnwrap(inner.slant?.hull)
        XCTAssertTrue(inner.slants)
        XCTAssertEqual(area(Contour.cut(inner.outlined(rect, Radii()), by: hull)), area(hull), accuracy: 1e-6)
        XCTAssertFalse(covers([hull], slant.at(Spot(2, 2)).x, slant.at(Spot(2, 2)).y))
        XCTAssertTrue(covers([hull], slant.at(Spot(7, 7)).x, slant.at(Spot(7, 7)).y))
        let whole = area(hull)
        inner.narrow(to: CGRect(x: 40, y: 0, width: 80, height: 60), Radii())
        XCTAssertEqual(area(try XCTUnwrap(inner.slant?.hull)), whole / 2, accuracy: 0.5)
        XCTAssertEqual(Contour.cut(hull, by: []), [])
    }

    func testAStraightEvenMatrixTakesTheUsualWay() {
        for t in [Affine(), Affine(a: 2, d: 2, tx: 5, ty: 7)] {
            var canvas = canvas(t)
            XCTAssertFalse(canvas.slants)
            canvas.narrow(to: CGRect(x: 0, y: 0, width: 80, height: 60), Radii(20))
            XCTAssertNil(canvas.slant?.hull)
        }
        XCTAssertTrue(canvas(Affine(a: 1.25, d: 0.9)).slants)
        var plain = Canvas()
        plain.t = slant
        XCTAssertFalse(plain.slants)
    }

    func testTextAndPicturesStandStraightInTheMiddle() {
        let rect = CGRect(x: 10, y: 20, width: 60, height: 30)
        for t in [slant, Affine.rotation(2).then(.translation(9, 9)), Affine(a: -1.2, b: 0.1, c: 0.3, d: 0.8), Affine(a: 1.25, d: 0.9)] {
            for evenly in [true, false] {
                let shown = canvas(t).facing(rect, evenly: evenly).t, center = t.apply(40, 35), at = shown.apply(40, 35)
                XCTAssertTrue(evenly ? shown.isEven : shown.isStraight)
                XCTAssertEqual(at.x, center.x, accuracy: 1e-9)
                XCTAssertEqual(at.y, center.y, accuracy: 1e-9)
                XCTAssertEqual(shown.magnitude, t.magnitude, accuracy: evenly ? 1e-9 : 0.1)
            }
        }
        let turned = canvas(.rotation(1)).facing(rect).t
        XCTAssertEqual(turned.a, 1, accuracy: 1e-9)
        XCTAssertEqual(turned.d, 1, accuracy: 1e-9)
    }

    func testGradientsRunAlongTheSlantedEdges() throws {
        let rect = CGRect(x: 0, y: 0, width: 80, height: 60)
        let gradient = Gradient(stops: [(0, Ink(0, 0, 0)), (1, Ink(1, 1, 1))], angle: 90)
        for t in [slant, slant.then(.rotation(0.7)), Affine(a: -1, b: 0.2, c: 0, d: 1.5)] {
            let box = Area(left: -30, top: -20, right: 200, bottom: 170)
            let shown = try XCTUnwrap(Shading.across(gradient, rect, on: t)?.gradient(over: box, alpha: 1))
            let angle = (shown.angle - 90) * .pi / 180, way = Spot(cos(angle), sin(angle)), reach = abs(way.x) * box.width + abs(way.y) * box.height
            for (x, y) in [(0.0, 0.0), (0, 60), (20, 10), (80, 0), (80, 60)] {
                let at = Contour.dot(t.at(Spot(x, y)) - Spot(85, 75), way) / reach + 0.5
                XCTAssertEqual((at - shown.stops[0].at) / (shown.stops[1].at - shown.stops[0].at), x / 80, accuracy: 1e-9)
            }
        }
    }

    func testStrokesHaveTheirCornersAndEnds() {
        let square = Contour(points: [Spot(0, 0), Spot(20, 0), Spot(20, 20), Spot(0, 20)], closed: true)
        for points in [square.points, square.points.reversed()] {
            let shapes = (0...2).map { Nib(width: 4, join: $0, scale: 4).shapes(Contour(points: points, closed: true)) }
            XCTAssertEqual(shapes.map { covers($0, -1.9, -1.9) }, [true, false, false])
            XCTAssertEqual(shapes.map { covers($0, -1.3, -1.3) }, [true, true, false])
            for shape in shapes {
                XCTAssertTrue(covers(shape, 10, 1.9) && covers(shape, 10, -1.9) && covers(shape, 0.9, 0.9))
                XCTAssertFalse(covers(shape, 10, 2.1) || covers(shape, 10, -2.1) || covers(shape, 10, 10))
                XCTAssertTrue(shape.allSatisfy { area($0) > 0 })
            }
        }
        let line = Contour(points: [Spot(0, 0), Spot(10, 0)], closed: false)
        let ends = (0...2).map { Nib(width: 4, cap: $0, scale: 4).shapes(line) }
        XCTAssertEqual(ends.map { covers($0, 11.9, 0) }, [false, true, true])
        XCTAssertEqual(ends.map { covers($0, -1.8, 1.8) }, [false, false, true])
    }

    func testACurveIsOneStripOfItsWidth() {
        let circle = Contour(points: Contour.arc(.zero, 30, from: 0, by: 2 * .pi, scale: 4), closed: true), shapes = Nib(width: 6, scale: 4).shapes(circle)
        XCTAssertEqual(shapes.count, 2)
        XCTAssertEqual(shapes.reduce(0) { $0 + area($1) }, .pi * (33 * 33 - 27 * 27), accuracy: 2)
        let tight = Nib(width: 20, scale: 4).shapes(Contour(points: Contour.arc(.zero, 4, from: 0, by: .pi, scale: 4), closed: false))
        XCTAssertTrue(tight.allSatisfy { area($0) > 0 })
        XCTAssertTrue(covers(tight, 0, 13.8))
    }

    func testDashesKeepTheirLengthInTheView() {
        func ink(_ dash: [Double], _ contour: Contour) -> Double { Nib(width: 1, dash: dash).shapes(contour).reduce(0) { $0 + area($1) } }
        let line = Contour(points: [Spot(0, 0), Spot(6, 0), Spot(10, 0)], closed: false)
        XCTAssertEqual(ink([2, 1], line), 7, accuracy: 1e-9)
        XCTAssertEqual(ink([3], line), 6, accuracy: 1e-9)
        XCTAssertEqual(Nib(width: 1, dash: [2, 1]).shapes(line).count, 4)
        XCTAssertEqual(ink([0.000001, 0.000001], Contour(points: [Spot(0, 0), Spot(10_000, 0)], closed: false)), 10_000, accuracy: 1e-6)
    }
}
