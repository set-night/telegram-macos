@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ReplicateTests: XCTestCase {
    private let size = CGSize(width: 100, height: 100)

    private func places(_ fields: [String: Value], of point: CGPoint) throws -> [(x: Double, y: Double, opacity: Double, delay: Double)] {
        var places: [(x: Double, y: Double, opacity: Double, delay: Double)] = []
        try XCTUnwrap(Replicas(.record(LoomRecord(fields)))).forEach(in: size, on: Canvas()) { canvas, delay in
            let p = canvas.t.apply(Double(point.x), Double(point.y))
            places.append((p.x, p.y, canvas.alpha, delay))
        }
        return places
    }

    func testCopiesTurnAroundTheMiddleOfTheView() throws {
        let places = try places(["count": .int(4), "rotation": .double(90), "delay": .double(0.5), "opacity": .double(-0.25)], of: CGPoint(x: 50, y: 10))
        let expected = [(50.0, 10.0), (90, 50), (50, 90), (10, 50)]
        XCTAssertEqual(places.count, 4)
        for (place, point) in zip(places, expected) {
            XCTAssertEqual(place.x, point.0, accuracy: 1e-9)
            XCTAssertEqual(place.y, point.1, accuracy: 1e-9)
        }
        XCTAssertEqual(places.map(\.opacity), [1, 0.75, 0.5, 0.25])
        XCTAssertEqual(places.map(\.delay), [0, 0.5, 1, 1.5])
    }

    func testEveryCopyStartsFromThePreviousOne() throws {
        let places = try places(["count": .int(3), "x": .double(20), "scale": .double(0.5)], of: CGPoint(x: 70, y: 50))
        XCTAssertEqual(places.map(\.x), [70, 80, 85])
        XCTAssertEqual(try self.places(["count": .int(9), "opacity": .double(-0.5)], of: .zero).count, 2)
    }

    func testAGradientSeenThroughAPartKeepsItsColors() throws {
        let black = Ink(0, 0, 0), white = Ink(1, 1, 1)
        let whole = CGRect(x: 0, y: 0, width: 50, height: 100)
        for turn in [0.0, .pi / 2] {
            let shading = try XCTUnwrap(Shading(Gradient(stops: [(0, black), (1, white)], angle: 180), whole, on: .rotation(turn)))
            let part = Affine.rotation(turn).area(CGRect(x: 10, y: 25, width: 20, height: 50))
            let seen = try XCTUnwrap(shading.gradient(over: part, alpha: 0.5))
            XCTAssertEqual(seen.stops[0].at, -0.5, accuracy: 1e-9)
            XCTAssertEqual(seen.stops[1].at, 1.5, accuracy: 1e-9)
            XCTAssertEqual(seen.stops.map(\.ink.a), [0.5, 0.5])
            XCTAssertEqual(seen.angle, 180 + turn * 180 / .pi, accuracy: 1e-9)
        }
    }

    private func shot(_ body: String, wait: Double = 0.1) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.frame(width: 100, height: 100)"), title: "", size: size, state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["copies.loom", "--wait", String(wait), "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func dot(_ x: Int) -> String { "Rect().fill(\"#ff0000\").frame(width: 10, height: 10).margin(leading: \(x), top: 20)" }

    func testMovedCopiesLookLikeSeparateViews() throws {
        let copies = try shot("ZStack(alignment: .topLeading) { \(dot(10)) }.frame(width: 100, height: 100).replicate(count: 3, x: 20)")
        XCTAssertEqual(copies, try shot([10, 30, 50].map(dot).joined(separator: "; ")))
        XCTAssertNotEqual(copies, try shot(dot(10)))
    }

    func testTheBackgroundOfAReplicatedViewIsDrawnOnce() throws {
        func plate(_ copies: String) -> String { "ZStack(alignment: .topLeading) { }.frame(width: 100, height: 100).background(\"#0000ff40\")\(copies)" }
        XCTAssertEqual(try shot(plate(".replicate(count: 5, opacity: -0.1)")), try shot(plate("")))
    }

    func testADelayMakesTheCopiesLag() throws {
        let images = try Images(icons: nil, media: nil)
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
        let source = "ZStack { ZStack { Image(\"dot\").frame(width: 10, height: 10) }.frame(width: 40, height: 40).replicate(count: 2, delay: 0.1) }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.5)"
        let session = LoomLayoutSession(document: try LoomCompiler.compile(source), state: [:], measurer: type, environment: try Environment(nil), libraries: .standard, trust: .app,
                                        visibleRowsOnly: true, imageSizes: { images.size($0) })
        let painter = Painter(type: type, images: images, document: session.runtime.document)
        var lags: [Double] = []
        painter.art = { [unowned painter] _, _, _ in
            lags.append(painter.lag)
            return true
        }
        _ = painter.paint(session.layout(in: size), size: size, background: .clear)
        XCTAssertEqual(lags, [0, 0.1, 0.5, 0.6])
        XCTAssertEqual(painter.lag, 0)
    }

    func testAMaskShowsTheFillOnlyInsideItsShapes() throws {
        func fill(_ mask: String) -> String { "Rect().gradient(colors: [\"#ff0000\", \"#0000ff\"], angle: 90).frame(width: 100, height: 100)\(mask)" }
        let ring = "Path(\"M50 10 L90 50 L50 90 L10 50 Z\").contentMode(\"original\").border(\"#FFFFFF\", 4).frame(width: 100, height: 100)"
        let masked = try shot(fill(".mask { \(ring) }"))
        XCTAssertNotEqual(masked, try shot(fill("")))
        XCTAssertNotEqual(masked, try shot(""))
        XCTAssertEqual(try shot(fill(".mask { ZStack { }.frame(width: 100, height: 100) }")), try shot(""))
    }

    func testCopiesInsideAMaskAreCutOutOfOneFill() throws {
        func loading(_ copies: String) -> String {
            """
            Rect().gradient(colors: ["#34C76F", "#3DA1FD"], angle: 90).frame(width: 100, height: 100)
                .mask {
                    ZStack(alignment: .topLeading) {
                        Path("M50 10 L56 10").contentMode("original").border("#FFFFFF", 3).lineCap("round").frame(width: 100, height: 100)
                    }.frame(width: 100, height: 100)\(copies)
                }
            """
        }
        XCTAssertNotEqual(try shot(loading(".replicate(count: 12, rotation: 30, delay: 0.025)")), try shot(loading("")))
    }
}
