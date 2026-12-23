@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class LineHeightTests: XCTestCase {
    private func heights(_ source: String) throws -> [CGFloat] {
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil))
        let session = LoomLayoutSession(document: try LoomCompiler.compile("VStack(alignment: .leading) { \(source) }"), measurer: type)
        var found: [CGFloat] = []
        session.layout(in: CGSize(width: 400, height: 900)).forEachDescendant { if $0.kind == .text { found.append($0.frame.height) } }
        return found
    }

    func testSystemTextHasTheDocumentedLines() throws {
        let sizes = [(10, 12), (11, 14), (12, 15), (13, 16), (14, 17), (15, 19), (16, 21), (17, 22), (18, 23), (20, 25), (26, 34)]
        XCTAssertEqual(try heights(sizes.map { "Text(\"Hg\").font(size: \($0.0))" }.joined(separator: "\n")), sizes.map { CGFloat($0.1) })
        XCTAssertEqual(try heights("Text(\"one\\ntwo\\nthree\").font(size: 15)\nText(\"bold\").font(size: 13, weight: \"bold\")"), [57, 16])
    }

    func testTheFirstBaselineIsWhereLoomUIPutsIt() throws {
        let sizes = [(10, 9), (11, 11), (12, 12), (13, 13), (14, 14), (15, 13), (16, 15), (17, 16), (18, 17), (20, 19), (26, 25)]
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil))
        for (size, baseline) in sizes {
            let height = CGFloat(size) * 1950 / 2048 + CGFloat(size) * 494 / 2048, line = height.rounded(.down)
            XCTAssertEqual(LoomLineGrid(height: line, spacing: LoomTextBaseline.spacing(lineHeight: line)).baseline(0), CGFloat(baseline))
            let session = LoomLayoutSession(document: try LoomCompiler.compile("VStack { Text(\"Hg\").font(size: \(size)) }"), measurer: type)
            var texts: [Element] = []
            session.layout(in: CGSize(width: 400, height: 100)).forEachDescendant { if $0.kind == .text { texts.append($0) } }
            XCTAssertEqual(type.placed(try XCTUnwrap(texts.first)).block.baselines, [Double(baseline)], "\(size)")
        }
    }

    func testLettersAboveTheLineAreNotCut() throws {
        func shot(_ modifiers: String, _ cover: String = "") throws -> Data {
            let source = "ZStack(alignment: .topLeading) { Text(\"\u{c5}\u{1ebe}g\").font(size: 15).color(\"#000000\")\(modifiers)\n\(cover)\n}.fillWidth().fillHeight().background(\"#ffffff\")"
            let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: CGSize(width: 80, height: 60), state: [:])
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: file) }
            XCTAssertTrue(try Desktop.run(screen, Options(["line.loom", "--scale", "2", "--shot", file.path])))
            return try Data(contentsOf: file)
        }
        let text = try shot(".offset(x: 20, y: 20)")
        XCTAssertEqual(text, try shot(".lineHeight(points: 40).offset(x: 20, y: 7.5)"))
        XCTAssertNotEqual(text, try shot(".offset(x: 20, y: 20)", "Rect().fill(\"#ffffff\").frame(width: 80, height: 20)"))
    }

    func testSpansTakeTheLineOfTheTextsOwnFont() throws {
        let spans = "Text(spans: [[\"text\": \"1\", \"size\": 26], [\"text\": \".50\", \"size\": 11]])"
        XCTAssertEqual(try heights("\(spans).font(size: 13)\n\(spans).font(size: 20)"), [16, 25])
    }

    func testAnExplicitLineHeightStays() throws {
        XCTAssertEqual(try heights("Text(\"a\\nb\").font(size: 13).lineHeight(points: 20)"), [40])
    }
}
