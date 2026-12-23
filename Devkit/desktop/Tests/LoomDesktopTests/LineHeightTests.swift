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

    func testSpansTakeTheLineOfTheTextsOwnFont() throws {
        let spans = "Text(spans: [[\"text\": \"1\", \"size\": 26], [\"text\": \".50\", \"size\": 11]])"
        XCTAssertEqual(try heights("\(spans).font(size: 13)\n\(spans).font(size: 20)"), [16, 25])
    }

    func testAnExplicitLineHeightStays() throws {
        XCTAssertEqual(try heights("Text(\"a\\nb\").font(size: 13).lineHeight(points: 20)"), [40])
    }
}
