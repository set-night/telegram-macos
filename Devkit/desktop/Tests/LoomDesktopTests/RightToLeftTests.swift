@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class RightToLeftTests: XCTestCase {
    private var type: Typesetter!

    override func setUpWithError() throws {
        type = try Typesetter(palette: Palette(file: nil, name: "Day"), images: Images(icons: nil, media: nil))
    }

    private func text(_ source: String) throws -> Element {
        let session = LoomLayoutSession(document: try LoomCompiler.compile("VStack(alignment: .leading) { \(source) }"), measurer: type)
        func find(_ e: Element) -> Element? { e.kind == .text ? e : e.children.lazy.compactMap(find).first }
        return try XCTUnwrap(find(session.layout(in: CGSize(width: 400, height: 200))))
    }

    func testNaturalAlignmentPutsRightToLeftLinesOnTheRight() throws {
        func lead(_ text: Element) -> Double { type.block(text, width: 260).lead(0, width: 260, align: text.style.textAlign) }
        let hebrew = try text("Text(\"שלום\").textAlign(.natural).frame(width: 260)")
        XCTAssertEqual(lead(hebrew), 260 - type.block(hebrew, width: 260).widths[0], accuracy: 0.01)
        XCTAssertEqual(lead(try text("Text(\"Hello\").textAlign(.natural).frame(width: 260)")), 0)
        XCTAssertEqual(lead(try text("Text(\"שלום\").frame(width: 260)")), 0)
    }

    func testLinksOfAHebrewLineReadFromRightToLeft() throws {
        let line = try text("Text(spans: [[\"text\": \"אחד \", \"link\": \"1\"], [\"text\": \"שתיים\", \"size\": 17, \"link\": \"2\"], [\"text\": \" שלוש\", \"link\": \"3\"]])")
        let frames = type.links(line).map(\.frame)
        XCTAssertEqual(frames.count, 3)
        XCTAssertGreaterThan(frames[0].minX, frames[1].maxX - 1)
        XCTAssertGreaterThan(frames[1].minX, frames[2].maxX - 1)
    }

    func testASelectionAcrossBothDirectionsHasSeparateBoxes() throws {
        let block = type.block(try text("Text(\"one שלום two\")"), width: 400)
        let from = "one ".utf8.count + 4, to = "one שלום tw".utf8.count
        XCTAssertEqual(block.rects(from, to).count, 2)
        XCTAssertEqual(type.block(try text("Text(\"one two\")"), width: 400).rects(1, 5).count, 1)
    }
}
