import XCTest
@testable import LoomTools

final class CodeGutterTests: XCTestCase {
    private let gutter = LoomCodeGutter(caretLine: 2, errorLine: 5, diagnostics: [2: false, 3: true, 4: false], changed: [4])
    private let row = CGRect(x: 0, y: 30, width: 400, height: 16)

    func testALineTakesTheColorOfItsWorstMark() {
        XCTAssertEqual((1 ... 5).map(gutter.tone), [.plain, .warning, .error, .warning, .error])
        XCTAssertEqual(LoomCodeGutter(caretLine: 2).tone(2), .caret)
        XCTAssertEqual((1 ... 5).map(gutter.isError), [nil, false, true, false, true])
        XCTAssertEqual((1 ... 5).map { LoomCodeGutter.answers($0, gutter.diagnostics, errorLine: gutter.errorLine) }, [false, true, true, true, true])
    }

    func testOneErrorMakesTheLineAnError() {
        func mark(_ line: Int, _ isError: Bool) -> CodeDiagnosticMark { CodeDiagnosticMark(line: line, column: 1, range: NSRange(), message: "", isError: isError, hasQuickFix: false) }
        XCTAssertEqual(LoomCodeGutter.diagnosticLines([mark(1, false), mark(1, true), mark(1, false), mark(2, false)]), [1: true, 2: false])
    }

    func testPlacesInARow() {
        XCTAssertEqual(gutter.band(row), CGRect(x: 0, y: 30, width: 49, height: 16))
        XCTAssertEqual(gutter.caret(row), CGRect(x: 0, y: 31, width: 2.5, height: 14))
        XCTAssertEqual(gutter.caret(CGRect(x: 0, y: 0, width: 1, height: 3)).height, 4)
        XCTAssertEqual(gutter.change(4, row), CGRect(x: 45, y: 30, width: 3, height: 16))
        XCTAssertNil(gutter.change(3, row))
        XCTAssertEqual(gutter.dot(row), CGRect(x: 6, y: 34.5, width: 7, height: 7))
        XCTAssertEqual(gutter.number(CGSize(width: 12, height: 10), row), CGPoint(x: 29, y: 33))
        let narrow = LoomCodeGutter(width: 40, caretLine: 1, changed: [1])
        XCTAssertEqual([narrow.band(row).width, narrow.change(1, row)?.minX, narrow.number(CGSize(width: 12, height: 10), row).x], [39, 35, 19])
    }

    private func rows(_ text: String, through end: Int? = nil) -> [Int] {
        var rows = [0]
        while let next = LoomCodeGutter.next(after: rows[rows.count - 1], in: text as NSString, through: end ?? text.utf16.count) { rows.append(next) }
        return rows
    }

    func testEveryLineHasANumber() {
        XCTAssertEqual(rows("ab\n👋\r\nc"), [0, 3, 7])
        XCTAssertEqual(rows("ab\n"), [0, 3])
        XCTAssertEqual(rows("ab"), [0])
        XCTAssertEqual(rows(""), [0])
        XCTAssertEqual(rows("a\n\nb"), [0, 2, 3])
        XCTAssertEqual(rows("a\nb\nc\nd", through: 4), [0, 2, 4])
        XCTAssertEqual(rows("a\nb\nc\nd", through: 3), [0, 2])
    }
}
