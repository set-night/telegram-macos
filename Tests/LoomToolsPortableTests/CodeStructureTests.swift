import XCTest
@testable import LoomTools

final class CodeStructureTests: XCTestCase {
    private func index(_ text: String) -> LineOffsetIndex {
        var index = LineOffsetIndex()
        index.rebuild(text)
        return index
    }

    func testOffsetsCountUTF16UnitsPerLine() {
        let text = "a👋b\nשלום\r\n\nend", lines = index(text)
        XCTAssertEqual(lines.starts, [0, 5, 11, 12])
        XCTAssertEqual(lines.totalLength, text.utf16.count)
        XCTAssertTrue(lines.mayContainNonASCII)
        XCTAssertFalse(index("abc\n").mayContainNonASCII)
        XCTAssertEqual([0, 4, 5, 10, 11, 12, 15, 99, -3].map(lines.line), [1, 1, 2, 2, 3, 4, 4, 4, 1])
        XCTAssertEqual([lines.lineAndColumn(forOffset: 3).column, lines.lineAndColumn(forOffset: 7).column], [4, 3])
        XCTAssertEqual([1, 2, 4, 9, 0].map(lines.offset), [0, 5, 12, 12, 0])
    }

    func testAnEditInsideALineMovesTheLinesBelow() {
        var random = SystemRandomNumberGenerator()
        let pieces = ["a", "👋", "ש", "\n", " ", "é"]
        for _ in 0 ..< 400 {
            var text = (0 ..< 12).map { _ in pieces.randomElement(using: &random) ?? "" }.joined()
            var lines = index(text)
            for _ in 0 ..< 6 {
                let units = Array(text.utf16), from = Int.random(in: 0 ... units.count, using: &random), length = Int.random(in: 0 ... min(3, units.count - from), using: &random)
                let new = (pieces.randomElement(using: &random) ?? "") + (pieces.randomElement(using: &random) ?? "")
                let next = Array(units[..<from]) + Array(new.utf16) + Array(units[(from + length)...])
                let moved = lines.applyEdit(range: NSRange(location: from, length: length), replacement: new, newLength: next.count)
                XCTAssertEqual(moved, !new.contains("\n") && !units[from ..< from + length].contains(10), "\(units) \(from) \(length) \(new)")
                let fresh = { () -> LineOffsetIndex in
                    var starts = LineOffsetIndex()
                    starts.rebuild(String(decoding: next, as: UTF16.self))
                    return starts
                }()
                guard moved, String(decoding: next, as: UTF16.self).utf16.count == next.count else { break }
                XCTAssertEqual(lines.starts, fresh.starts)
                XCTAssertEqual(lines.totalLength, next.count)
                text = String(decoding: next, as: UTF16.self)
            }
        }
        var lines = index("ab\ncd")
        XCTAssertFalse(lines.applyEdit(range: NSRange(location: 0, length: 1), replacement: "x", newLength: 9))
        XCTAssertTrue(lines.applyEdit(range: NSRange(location: 1, length: 0), replacement: "é", newLength: 6))
        XCTAssertTrue(lines.mayContainNonASCII)
    }

    private func match(_ text: String, _ caret: Int, ignoring: Set<Int> = []) -> [Int]? {
        LoomCodeBrackets.match(in: text as NSString, caret: caret) { ignoring.contains($0) }.map { [$0.0, $0.1] }
    }

    func testBracketsMatchAroundTheCaret() {
        let text = "f(a[1], {👋}) )"
        XCTAssertEqual(match(text, 1), [1, 12])
        XCTAssertEqual(match(text, 2), [1, 12])
        XCTAssertEqual(match(text, 13), [1, 12])
        XCTAssertEqual(match(text, 4), [3, 5])
        XCTAssertEqual(match(text, 8), [8, 11])
        XCTAssertNil(match(text, 15))
        XCTAssertNil(match(text, 0))
        XCTAssertNil(match("(", 0))
        XCTAssertEqual(match("(()", 0), nil)
        XCTAssertEqual(match("(()", 1), [1, 2])
        XCTAssertEqual(match("([)]", 0), [0, 2])
    }

    func testBracketsInStringsDoNotCount() {
        XCTAssertEqual(match("(\")\")", 0, ignoring: [2]), [0, 4])
        XCTAssertEqual(match("(\"(\")", 4, ignoring: [2]), [0, 4])
        XCTAssertNil(match("(a)", 0, ignoring: [0]))
        XCTAssertEqual(match("x(a)", 1, ignoring: []), [1, 3])
    }

    func testMatchingStopsAfterItsReach() {
        func far(_ gap: Int) -> String { "(" + String(repeating: " ", count: gap) + ")" }
        XCTAssertEqual(match(far(LoomCodeBrackets.reach - 1), 0), [0, LoomCodeBrackets.reach])
        XCTAssertNil(match(far(LoomCodeBrackets.reach), 0))
        XCTAssertNil(match(far(LoomCodeBrackets.reach), LoomCodeBrackets.reach + 2))
    }

    func testTheScannerFindsColorsAndPictures() {
        XCTAssertEqual(LoomCodeLineScanner.colorTokens(in: ##"Text("שלום 👋").color(.accent).fill( .card ) "#FF00aa" color: .text"##, limit: 9),
                       [.token("accent"), .token("card"), .hex("#FF00aa"), .token("text")])
        XCTAssertEqual(LoomCodeLineScanner.colorTokens(in: ##".color(.a).tint(.b).border(1, .c)"##, limit: 2), [.token("a"), .token("b")])
        XCTAssertEqual(LoomCodeLineScanner.colorTokens(in: ##".color(12) "#12345" "#1234567" "#123456789""##, limit: 9), [])
        XCTAssertEqual(LoomCodeLineScanner.colorTokens(in: "color\u{2003}: .wide", limit: 1), [.token("wide")])
        XCTAssertEqual(LoomCodeLineScanner.imageCalls(in: #"Image("a👋") RowIcon ( name : "b" ) Image("") Image("c\n")"#, limit: 9), ["a👋", "b"])
        XCTAssertEqual(LoomCodeLineScanner.imageCalls(in: #"Image("a") Image("b")"#, limit: 1), ["a"])
        XCTAssertEqual(LoomCodeLineScanner.imageCalls(in: #"Image("a")"#, limit: 0), [])
    }
}
