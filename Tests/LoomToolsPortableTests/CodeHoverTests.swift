import XCTest
@testable import LoomTools

final class CodeHoverTests: XCTestCase {
    func testAMarkExplainsItself() throws {
        let marks = [CodeDiagnosticMark(line: 2, column: 7, range: NSRange(location: 4, length: 3), message: "שגיאה 👋", isError: true, hasQuickFix: true),
                     CodeDiagnosticMark(line: 2, column: 8, range: NSRange(location: 5, length: 9), message: "later", isError: false, hasQuickFix: false)]
        let first = try XCTUnwrap(LoomCodeHover.diagnostic(at: 6, in: marks)), second = try XCTUnwrap(LoomCodeHover.diagnostic(at: 7, in: marks))
        XCTAssertEqual(first.range, NSRange(location: 4, length: 3))
        XCTAssertEqual([first.entry.name, first.entry.signature, first.entry.summary], ["Compile Error", "Line 2, Column 7", "שגיאה 👋"])
        XCTAssertNotNil(first.entry.example)
        XCTAssertEqual([second.entry.name, second.entry.detail], ["Compiler Warning", "later"])
        XCTAssertNil(second.entry.example)
        XCTAssertNil(LoomCodeHover.diagnostic(at: 3, in: marks))
        XCTAssertNil(LoomCodeHover.diagnostic(at: 14, in: marks))
    }

    func testAPopoverStaysAtTheText() {
        XCTAssertEqual(LoomCodeHover.anchor(NSRange(location: 2, length: 3), in: 10), NSRange(location: 2, length: 3))
        XCTAssertEqual(LoomCodeHover.anchor(NSRange(location: 8, length: 9), in: 10), NSRange(location: 8, length: 2))
        XCTAssertEqual(LoomCodeHover.anchor(NSRange(location: 20, length: 3), in: 10), NSRange(location: 10, length: 0))
        XCTAssertEqual(LoomCodeHover.anchor(NSRange(location: -4, length: 3), in: 10), NSRange(location: 0, length: 3))
    }

    func testColorsAndLiterals() {
        XCTAssertEqual(LoomCodeHover.shades(day: "#fff", night: "#000", or: "x"), "Day #fff  ·  Night #000")
        XCTAssertEqual(LoomCodeHover.shades(day: nil, night: "#000", or: "x"), "Night #000")
        XCTAssertEqual(LoomCodeHover.shades(day: nil, night: nil, or: "x"), "x")
        XCTAssertEqual(LoomCodeHover.literal(NSRange(location: 1, length: 5), in: "(\"a👋\")"), "a👋")
        XCTAssertNil(LoomCodeHover.literal(NSRange(location: 1, length: 9), in: "(\"a\")"))
    }

    private func listing(_ marked: String, typed: Int = 0) -> LoomCodeListing {
        let parts = marked.components(separatedBy: "|"), caret = parts[0].utf16.count
        return LoomCodeListing(NSRange(location: caret - typed, length: typed), in: parts.joined(), caret: caret)
    }

    func testTheListOpensForNamesAndTriggers() {
        XCTAssertTrue(listing("Tex|", typed: 3).opens(2, first: "Text", asked: false))
        XCTAssertFalse(listing("Text|", typed: 4).opens(1, first: "Text", asked: true))
        XCTAssertTrue(listing("Text|", typed: 4).opens(2, first: "Text", asked: false))
        XCTAssertFalse(listing("Tex|", typed: 3).opens(0, first: nil, asked: true))
        XCTAssertEqual(["a.|", "9.|", ".|", "$|", "f(|", "\"|", "\"a\"|", "|"].map { listing($0).opens(9, first: "x", asked: false) }, [true, false, true, true, false, true, false, false])
        XCTAssertTrue(listing("f(|").opens(9, first: "x", asked: true))
    }

    func testTheListClosesWhenTheCaretLeaves() {
        let range = NSRange(location: 4, length: 2)
        XCTAssertEqual([3, 4, 7, 8].map { LoomCodeListing.keeps(range, caret: $0) }, [false, true, true, false])
    }
}
