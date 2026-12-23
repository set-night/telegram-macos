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

    private func column(_ value: Value, _ name: String) -> [Value] { (value.asList ?? []).map { $0.fields?[name] ?? .null } }

    func testTextFunctionsReportTheLineAsItIsDrawn() throws {
        let queries = TextQueries(type), spans: Value = [["text": "אב ", "size": 13], ["text": "גד", "size": 17], ["text": " one", "size": 13]]
        let list = queries.clusters([spans, 13])
        XCTAssertEqual(column(list, "text"), ["o", "n", "e", " ", "ד", "ג", " ", "ב", "א"])
        XCTAssertEqual(column(list, "index"), [6, 7, 8, 5, 4, 3, 2, 1, 0])
        XCTAssertEqual(column(list, "glyphIndex"), [0, 1, 2, 3, 4, 5, 6, 7, 8])
        let block = type.block(try text("Text(spans: [[\"text\": \"אב \", \"size\": 13], [\"text\": \"גד\", \"size\": 17], [\"text\": \" one\", \"size\": 13]])"), width: 400)
        let characters = Array("אב גד one")
        for (at, x, width) in zip(column(list, "index"), zip(column(list, "x"), column(list, "width"))).map({ ($0.asInt ?? 0, $1.0.asDouble ?? -1, $1.1.asDouble ?? -1) }) {
            let from = String(characters[..<at]).utf8.count, drawn = try XCTUnwrap(block.rects(from, from + String(characters[at]).utf8.count).first)
            XCTAssertEqual(x, Double(drawn.minX), accuracy: 0.01)
            XCTAssertEqual(width, Double(drawn.width), accuracy: 0.01)
        }
        let carets = zip(column(list, "caret"), column(list, "caretEnd")).map { ($0.asDouble ?? 0) > ($1.asDouble ?? 0) }
        XCTAssertEqual(carets, [false, false, false, true, true, true, true, true, true])
    }

    func testFramesAndTheEllipsisOfAHebrewText() throws {
        let queries = TextQueries(type)
        XCTAssertEqual(column(queries.frames(["שלום", 13]), "rtl"), [true])
        XCTAssertEqual(column(queries.frames(["Hello", 13]), "rtl"), [false])
        XCTAssertEqual(column(queries.frames(["שלום one", 13]), "rtl"), [false])
        XCTAssertEqual(column(queries.frames(["שלום one", 13, 400, 1]), "rtl"), [true])
        let cut = queries.clusters(["שלום לכולם וברוכים הבאים", 13, 80, 1])
        XCTAssertEqual(column(cut, "text").first, "…")
        XCTAssertEqual(column(cut, "x").first, 0.0)
        XCTAssertEqual(column(cut, "text").last, "ש")
        XCTAssertEqual(column(queries.clusters(["Hello wonderful world", 13, 80, 1]), "text").last, "…")
        XCTAssertEqual(column(queries.lines(["שלום לכולם", 13, 50]), "text"), ["שלום ", "לכולם"])
    }
}
