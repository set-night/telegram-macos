@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class TextQueriesTests: XCTestCase {
    private struct Grid: TextLines {
        var ranges: [Range<Int>]
        var trailing = 0
        var truncated = false
        var cut: Int? { truncated ? ranges[ranges.count - 1].upperBound : nil }
        var backwards = false
        var step = 1
        var joined: Range<Int>?
        var lines: Int { ranges.count }
        var widths: [Double] { ranges.enumerated().map { Double($1.count) * 10 - ($0 == ranges.count - 1 ? truncated ? -6 : 0 : Double(trailing) * 10) } }
        var baselines: [Double] { ranges.indices.map { Double($0) * 18 + 13 } }
        let size = CGSize.zero
        let height = 18.0, ascent = 12.5, descent = 3.5
        func start(_ line: Int) -> Int { ranges[line].lowerBound }
        func x(_ line: Int, _ byte: Int) -> Double { Double(min(byte, ranges[line].upperBound) - ranges[line].lowerBound) * 10 }
        func glyph(_ line: Int, _ byte: Int) -> GlyphEdges {
            let range = ranges[line]
            if truncated, byte == range.upperBound { return GlyphEdges(left: x(line, byte), right: widths[line], start: byte) }
            guard range.contains(byte) else { return GlyphEdges(left: x(line, byte), right: x(line, byte), start: byte) }
            let part = joined.flatMap { $0.contains(byte) ? $0 : nil } ?? byte / step * step..<byte / step * step + step
            if backwards { return GlyphEdges(left: Double(range.upperBound - part.upperBound) * 10, right: Double(range.upperBound - part.lowerBound) * 10, start: part.lowerBound, backwards: true) }
            return GlyphEdges(left: x(line, part.lowerBound), right: x(line, part.upperBound), start: part.lowerBound)
        }
    }

    private var asked: [(source: Value, width: CGFloat, limit: Int?)] = []

    private func queries(_ grid: Grid) -> TextQueries {
        TextQueries(lay: { source, style, width, limit in
            self.asked.append((source, width, limit))
            let face = Face(family: "Sans", size: Double(style.font.size ?? 13), weight: 400), text = source.asString ?? LoomSpans.plainText(source)
            return text.isEmpty ? nil : LaidText(block: grid, spans: [Span(text: text, face: face)], base: face)
        })
    }

    private func column(_ value: Value, _ name: String) -> [Value] { (value.asList ?? []).map { $0.fields?[name] ?? .null } }

    func testClustersFollowTheLines() {
        let list = queries(Grid(ranges: [0..<3, 3..<6], trailing: 1, joined: 4..<6)).clusters(["ab cé", 13])
        XCTAssertEqual(column(list, "text"), ["a", "b", " ", "c", "é"])
        XCTAssertEqual(column(list, "index"), [0, 1, 2, 3, 4])
        XCTAssertEqual(column(list, "line"), [0, 0, 0, 1, 1])
        XCTAssertEqual(column(list, "caret"), [0.0, 10.0, 20.0, 0.0, 10.0])
        XCTAssertEqual(column(list, "caretEnd"), [10.0, 20.0, 30.0, 10.0, 30.0])
        XCTAssertEqual(column(list, "width"), [10.0, 10.0, 10.0, 10.0, 20.0])
        XCTAssertEqual(column(list, "top"), [0.0, 0.0, 0.0, 18.0, 18.0])
        XCTAssertEqual(column(list, "baseline"), [13.0, 13.0, 13.0, 31.0, 31.0])
        XCTAssertEqual(column(list, "glyphIndex"), [0, 1, 2, 0, 1])
        XCTAssertEqual(column(queries(Grid(ranges: [0..<1])).clusters([" ", 13]), "width"), [10.0])
        XCTAssertEqual(queries(Grid(ranges: [])).clusters(["", 13]), .list([]))
    }

    func testATruncatedLineEndsWithTheEllipsis() {
        let list = queries(Grid(ranges: [0..<3], truncated: true)).clusters(["abcdef", 13, 36, 1])
        XCTAssertEqual(column(list, "text"), ["a", "b", "c", "…"])
        XCTAssertEqual(column(list, "truncation"), [false, false, false, true])
        XCTAssertEqual(column(list, "index"), [0, 1, 2, -1])
        XCTAssertEqual(column(list, "caretEnd"), [10.0, 20.0, 30.0, 36.0])
        XCTAssertEqual(column(list, "x"), [0.0, 10.0, 20.0, 30.0])
        XCTAssertEqual(asked.last?.width, 36)
        XCTAssertEqual(asked.last?.limit, 1)
    }

    func testCharactersOfOneGlyphAreOneCluster() {
        let list = queries(Grid(ranges: [0..<5], joined: 1..<3)).clusters(["afib ", 13])
        XCTAssertEqual(column(list, "text"), ["a", "fi", "b", " "])
        XCTAssertEqual(column(list, "index"), [0, 1, 3, 4])
        XCTAssertEqual(column(list, "length"), [1, 2, 1, 1])
        XCTAssertEqual(column(list, "x"), [0.0, 10.0, 30.0, 40.0])
        XCTAssertEqual(column(list, "width"), [10.0, 20.0, 10.0, 10.0])
        XCTAssertEqual(column(list, "glyphIndex"), [0, 1, 2, 3])
    }

    func testRightToLeftClustersComeInVisualOrder() {
        let grid = Grid(ranges: [0..<6], backwards: true, step: 2), list = queries(grid).clusters(["שלו", 13])
        XCTAssertEqual(column(list, "text"), ["ו", "ל", "ש"])
        XCTAssertEqual(column(list, "x"), [0.0, 20.0, 40.0])
        XCTAssertEqual(column(list, "caret"), [20.0, 40.0, 60.0])
        XCTAssertEqual(column(list, "caretEnd"), [0.0, 20.0, 40.0])
        XCTAssertEqual(column(queries(grid).frames(["שלו", 13]), "rtl"), [true])
        XCTAssertEqual(column(queries(Grid(ranges: [0..<3])).frames(["abc", 13]), "rtl"), [false])
    }

    func testLinesAndFramesDescribeEachLine() {
        let grid = Grid(ranges: [0..<3, 3..<6], trailing: 1), lines = queries(grid).lines(["ab cde", 13, 30])
        XCTAssertEqual(column(lines, "text"), ["ab ", "cde"])
        XCTAssertEqual(column(lines, "index"), [0, 3])
        XCTAssertEqual(column(lines, "length"), [3, 3])
        XCTAssertEqual(column(lines, "width"), [20.0, 30.0])
        XCTAssertEqual(column(lines, "baseline"), [13.0, 13.0])
        let frames = queries(grid).frames(["ab cde", 13, 30, 2])
        XCTAssertEqual(column(frames, "y"), [13.0, 31.0])
        XCTAssertEqual(column(frames, "height"), [16.0, 16.0])
        XCTAssertEqual(queries(grid).containerSize(["ab cde", 13, 40]), [40.0, 32.0])
        XCTAssertEqual(asked.last?.width, 30)
    }

    func testFontAndInkScaleWithTheSize() throws {
        let font = try XCTUnwrap(queries(Grid(ranges: [0..<1])).font([["size": 20]]).fields)
        XCTAssertEqual(font["ascender"], 12.5)
        XCTAssertEqual(font["descender"], -3.5)
        XCTAssertEqual(font["capHeight"], 14.0)
        let ink = try XCTUnwrap(queries(Grid(ranges: [0..<1])).ink(["5", 20]).asList?.compactMap(\.asDouble))
        XCTAssertEqual(ink.count, 4)
        for (a, b) in zip(ink, [1.2, -14, 7.6, 14]) { XCTAssertEqual(a, b, accuracy: 1e-9) }
        XCTAssertEqual(queries(Grid(ranges: [0..<1])).ink([" ", 20]), .null)
        let snapped = try XCTUnwrap(queries(Grid(ranges: [0..<1])).ink(["5", 20, 2]).asList?.compactMap(\.asDouble))
        XCTAssertEqual(snapped, [-5, -15, 10, 16])
    }

    func testFontRecordsAreReadLikeOnMacOS() {
        XCTAssertEqual(TextQueries.plain(.null), 13)
        XCTAssertEqual(TextQueries.plain(["name": "Menlo-Bold", "size": 12]), ["size": 12, "monospaced": true])
        XCTAssertEqual(TextQueries.flat([["text": "a", "font": 20], ["text": "b", "size": 9, "font": ["size": 11, "weight": "bold"]], ["text": "c", "name": "Menlo"]]),
                       [["text": "a", "size": 20], ["text": "b", "size": 11, "weight": "bold"], ["text": "c", "mono": true]])
    }

    func testEmptyTextHasNoSize() {
        let empty = queries(Grid(ranges: [])), font: Value = ["name": "Menlo", "size": 12]
        XCTAssertEqual(empty.again("text.measure", ["", font]), [0.0, 0.0, 0])
        XCTAssertEqual(empty.again("text.drawingSize", ["", font]), [0.0, 0.0])
        XCTAssertEqual(empty.again("text.measure", ["", 13]), .null)
    }

    func testDocumentsReachTheQueries() throws {
        let source = "import text\nstate size = 20\nVStack { Rect().frame(width: text.font([\"size\": size]).capHeight, height: 10) }"
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: CGSize(width: 100, height: 100), state: [:])
        screen.frame(CGSize(width: 100, height: 100), scale: 1, time: 0)
        var width: CGFloat = 0
        screen.change(0) { $0.root.forEachDescendant { if $0.kind == .rect { width = $0.frame.width } } }
        XCTAssertEqual(width, 14)
    }
}
