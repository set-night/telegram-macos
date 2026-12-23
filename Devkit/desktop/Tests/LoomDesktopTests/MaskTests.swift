@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class MaskTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func cut(_ content: String) throws -> Painter.Cut {
        let document = try LoomCompiler.compile("ZStack { \(content) }")
        let type = try Typesetter(palette: Palette(file: nil, name: "Day"), images: Images(icons: nil, media: nil))
        let session = LoomLayoutSession(document: document, measurer: type, trust: .app), root = session.layout(in: size)
        let painter = Painter(type: type, images: type.images, document: document)
        var masked: Element?
        root.forEachDescendant { if masked == nil, $0.style.mask != .null { masked = $0 } }
        let e = try XCTUnwrap(masked)
        return painter.cut(e, Canvas(), CGRect(origin: .zero, size: e.frame.size), Area(CGRect(origin: .zero, size: size)))
    }

    private func round(_ content: String) throws -> (CGRect, Double) {
        var found: (CGRect, Double)?
        if case let .round(rect, radii) = try cut(content) { found = (rect, radii.tl) }
        return try XCTUnwrap(found, content)
    }

    private func painted(_ content: String) throws -> [String] {
        let screen = try Screen(document: LoomCompiler.compile("ZStack { \(content) }"), title: "", size: size, state: [:])
        var log: [String] = []
        screen.draw { name, canvas, rect in
            let ink = canvas.stencil.map { $0.ink(at: canvas.t.apply(CGPoint(x: rect.midX, y: rect.midY))) }
            log.append(name + (ink.map { String(format: " %.2f %.2f %.2f %.2f", $0.r, $0.g, $0.b, $0.a) } ?? ""))
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return log
    }

    func testRoundMasksClipEverythingInside() throws {
        let photo = "Media(\"photo\").frame(width: 60, height: 40)"
        XCTAssertTrue(try round(photo + ".mask(\"circle\")") == (CGRect(x: 10, y: 0, width: 40, height: 40), 20))
        XCTAssertTrue(try round(photo + ".mask(\"capsule\")") == (CGRect(x: 0, y: 0, width: 60, height: 40), 20))
        XCTAssertTrue(try round(photo + ".mask { Rect().fill(.white).cornerRadius(8).fillWidth().fillHeight() }") == (CGRect(x: 0, y: 0, width: 60, height: 40), 8))
        XCTAssertTrue(try round(photo + ".mask { HStack(spacing: 0) { Rect().fill(.white).frame(width: 20, height: 40) Spacer() } }") == (CGRect(x: 0, y: 0, width: 20, height: 40), 0))
    }

    func testAFlatBoxIsPaintedThroughItsMask() throws {
        XCTAssertEqual(try painted("Rect().fill(\"#ff0000\").frame(width: 40, height: 40).mask { Image(\"tail\") }"), ["tail 1.00 0.00 0.00 1.00"])
        XCTAssertEqual(try painted("Rect().fill(\"#ff0000\").frame(width: 40, height: 40).opacity(0.5).mask { Image(\"tail\") }"), ["tail 1.00 0.00 0.00 0.50"])
        let two = "ZStack { Rect().gradient(colors: [\"#000000\", \"#ffffff\"], angle: 0).frame(width: 40, height: 40) Media(\"photo\").frame(width: 10, height: 10) }"
        let log = try painted(two + ".mask { HStack(spacing: 0) { Image(\"dark\").frame(width: 20, height: 40) Image(\"light\").frame(width: 20, height: 40) } }")
        XCTAssertEqual(log, ["dark 0.25 0.25 0.25 1.00", "light 0.75 0.75 0.75 1.00", "photo"])
    }

    func testPathsShapeBoxesAndLeavePicturesAlone() throws {
        guard case .shape = try cut("Rect().fill(.white).frame(width: 40, height: 40).mask(path: \"M0 0H40V40Z\")") else { return XCTFail("no path mask") }
        for mask in ["path: \"\"", "path: nil", "path: \"M0 0H40V40Z\", outline: 2"] {
            guard case .nothing = try cut("Rect().fill(.white).frame(width: 40, height: 40).mask(\(mask))") else { return XCTFail(mask) }
        }
        XCTAssertEqual(try painted("Media(\"photo\").frame(width: 40, height: 40).mask(path: \"M0 0H40V40Z\")"), ["photo"])
    }

    func testOnlyWhatStaysRightIsPaintedThroughAMask() throws {
        let box = CGRect(x: 0, y: 0, width: 40, height: 40), red = Ink(1, 0, 0)
        func shows(_ radii: Radii, _ ink: Ink, single: Bool) -> Bool { Mask(box, single: single) { _ in }.shows(Canvas(), box, radii, ink, nil) }
        XCTAssertTrue(shows(Radii(), red, single: false))
        XCTAssertTrue(shows(Radii(), red.faded(0.5), single: true))
        XCTAssertFalse(shows(Radii(), red.faded(0.5), single: false))
        XCTAssertFalse(shows(Radii(8), red, single: true))
    }

    func testShapesAndMovingMasksWorkTogether() throws {
        let red = "Rect().fill(\"#ff0000\").frame(width: 40, height: 40)", tail = ".mask { Image(\"tail\").frame(width: 40, height: 40) }", faded = "tail 1.00 0.00 0.00 0.35"
        for source in ["ZStack { \(red)\(tail) }.mask(\"shimmer\")", "ZStack { \(red).mask(\"shimmer\") }\(tail)"] {
            let log = try painted(source)
            XCTAssertFalse(log.isEmpty, source)
            XCTAssertTrue(log.allSatisfy { $0 == faded }, "\(source): \(log)")
        }
        guard case .nothing = try cut(red + ".mask([\"value\": \"pending\", \"path\": \"M0 0H40V40Z\"])") else { return XCTFail("a moving mask has no shape") }
    }

    func testABorderedBoxKeepsItsMask() throws {
        let tail = ".mask { Image(\"tail\") }", red = "Rect().fill(\"#ff0000\").frame(width: 40, height: 40)"
        XCTAssertEqual(try painted(red + ".border(\"#00ff00\", width: 2)" + tail), ["tail 1.00 0.00 0.00 1.00"])
    }

    func testAConicGradientTakesTheShapeOfItsMask() throws {
        let sweep = "Rect().gradient(type: \"conic\", colors: [\"#000000\", \"#ffffff\"], center: [0.5, 0.5]).frame(width: 40, height: 40)"
        XCTAssertEqual(try painted(sweep + ".mask { Image(\"tail\").frame(width: 40, height: 40) }"), ["tail 0.50 0.50 0.50 1.00"])
    }

    func testOnlyAFrameAroundTheMaskIsLeftOut() throws {
        let mask = Mask(CGRect(x: 0, y: 0, width: 40, height: 40)) { _ in }, images = try Images(icons: nil, media: nil)
        func framed(_ data: String) throws -> Bool {
            let content = try XCTUnwrap(images.path(data)).content, node = try XCTUnwrap(content.nodes.first { !$0.group && $0.verbCount > 0 })
            return mask.isFramed(by: try XCTUnwrap(content.box(node)), content, node)
        }
        XCTAssertTrue(try framed("M0 0H40V40H0ZM10 10H30V30H10Z"))
        XCTAssertTrue(try framed("M1 1H41V41H1ZM11 11H31V31H11Z"))
        XCTAssertFalse(try framed("M0 0H40V40H0Z"))
        XCTAssertFalse(try framed("M5 5H35V35H5ZM10 10H30V30H10Z"))
        let content = try XCTUnwrap(images.path("M0 0H60V60H0ZM10 10H30V30H10Z")).content
        for i in 0..<50 {
            let at = CGFloat(i) * 7.3 + 0.1, side = 58 * (1 + CGFloat(i) / 90), shift = side * 0.9 / 68
            let mask = Mask(CGRect(x: at, y: at, width: side, height: side)) { _ in }
            for move in [-shift, shift] {
                XCTAssertTrue(mask.isFramed(by: CGRect(x: at - side / 58 + move, y: at - side / 58 + move, width: side * 60 / 58, height: side * 60 / 58), content, try XCTUnwrap(content.nodes.first { !$0.group && $0.verbCount > 0 })))
            }
        }
    }

    func testMasksOfPlainShapesStayWithTheirOwnPath() throws {
        guard case .nothing = try cut("Rect().fill(.white).frame(width: 40, height: 40).mask { Rect().gradient(colors: [\"#ffffff\", \"#ffffff00\"], angle: 90).fillWidth().fillHeight() }") else { return XCTFail("fade") }
    }

    func testAScrollViewUnderAShapeStaysFlat() {
        let size = CGSize(width: 160, height: 100)
        var canvas = Canvas()
        XCTAssertNotNil(ScrollBend(size, canvas, []))
        canvas.mask = Mask(CGRect(origin: .zero, size: size)) { _ in }
        XCTAssertNil(ScrollBend(size, canvas, []))
    }

    func testAGradientKeepsItsPlaceInAPartOfTheBox() {
        let gradient = Gradient(stops: [(0, Ink(0, 0, 0)), (0.5, Ink(1, 0, 0)), (1, Ink(1, 1, 1))], angle: 90)
        let whole = CGRect(x: 0, y: 0, width: 100, height: 20)
        let part = gradient.cut(from: whole, to: CGRect(x: 25, y: 5, width: 50, height: 5))
        XCTAssertEqual(part.stops.map(\.at), [0, 0.5, 1])
        XCTAssertEqual(part.stops.map(\.ink), [Ink(0.5, 0, 0), Ink(1, 0, 0), Ink(1, 0.5, 0.5)])
        XCTAssertEqual(gradient.ink(at: CGPoint(x: 75, y: 0), in: whole), Ink(1, 0.5, 0.5))
    }
}
