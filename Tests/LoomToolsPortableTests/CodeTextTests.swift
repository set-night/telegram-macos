import Foundation
import LoomCompiler
@testable import LoomTools
import XCTest

final class CodeTextTests: XCTestCase {
    private func named(_ text: String, _ language: LoomCodeLanguage, libraries: Set<String> = []) -> [String] {
        LoomCodeText.classify(text, language: language, libraries: libraries).map { "\($0.kind) \(NSString(string: text).substring(with: $0.range))" }
    }

    func testLoomNamesAreToldApart() {
        let tokens = named("state count = 1\nText(motion.spring).color(.red).frame(width: count)", .loom, libraries: ["motion"])
        for token in ["keyword state", "state count", "number 1", "view Text", "library motion", "member spring", "member color", "enumCase red", "member frame"] {
            XCTAssertTrue(tokens.contains(token), "\(token) in \(tokens)")
        }
        XCTAssertFalse(named("Text(motion.spring)", .loom).contains("library motion"))
        XCTAssertEqual(named("Text(1)", .plain), [])
    }

    func testJSONKeysAndValuesAreToldApart() {
        XCTAssertEqual(named(#"{"a\"b" : "👋", "n": [-1.5e3, true, nope]}"#, .json),
                       [#"key "a\"b""#, #"string "👋""#, #"key "n""#, "number -1.5e3", "literal true"])
        XCTAssertEqual(named("\"open\n1", .json), ["string \"open", "number 1"])
        XCTAssertEqual(named(#""a\"#, .json), [#"string "a\"#])
    }

    func testChangedLinesAreCountedInTheNewText() {
        func changed(_ old: String, _ new: String) -> Set<Int> { LoomCodeText.changedLines(from: old, to: new) }
        XCTAssertEqual(changed("a\nb\nc", "a\nb\nc"), [])
        XCTAssertEqual(changed("a\nb\nc", "a\nx\ny\nc"), [2, 3])
        XCTAssertEqual(changed("a\nb\nc", "a\nc"), [2])
        XCTAssertEqual(changed("a\n", "a"), [1])
        XCTAssertEqual(changed("", "\n\n"), [2, 3])
    }

    func testAnImportIsAWholeLine() {
        XCTAssertTrue(LoomCodeText.imports("Text()\r\n  import motion \r\n", "motion"))
        XCTAssertFalse(LoomCodeText.imports("import motions\n// import motion", "motion"))
    }

    func testJSONCompletesOnlyInsideAString() {
        let items = ["title", "Tint", "text"].map { LoomCompletionItem(label: $0, insert: $0, detail: "", kind: .value) }
        func complete(_ text: String, _ cursor: Int? = nil) -> (range: NSRange, items: [LoomCompletionItem]) {
            LoomCodeText.jsonCompletions(text, cursor: cursor ?? text.utf16.count, items: items)
        }
        let typed = complete(#"{"👋": "tI"#)
        XCTAssertEqual(typed.range, NSRange(location: 8, length: 2))
        XCTAssertEqual(typed.items.map(\.label), ["title", "Tint"])
        XCTAssertEqual(complete(#"{""#).items.count, 3)
        XCTAssertTrue(complete(#"{"title""#).items.isEmpty)
        XCTAssertTrue(complete("{\"ti\nti").items.isEmpty)
        XCTAssertEqual(complete(#"{"a\"ti"#).range, NSRange(location: 2, length: 5))
        XCTAssertEqual(complete("{", 9).range, NSRange(location: 1, length: 0))
        XCTAssertEqual(complete("{", -1).range, NSRange(location: 0, length: 0))
    }

    private func repaint(_ old: String, _ new: String, edited: NSRange) -> (range: NSRange, tokens: [LoomCodeToken])? {
        func tokens(_ text: String) -> [LoomCodeToken] { LoomCodeText.classify(text, language: .loom) }
        return LoomCodeText.repaint(from: tokens(old), to: tokens(new), edited: edited, delta: new.utf16.count - old.utf16.count, length: new.utf16.count)
    }

    func testAnEditRepaintsOnlyTheTokensItTouches() throws {
        let old = "Text(1)\nText(2)\nText(3)", new = "Text(1)\nText(25)\nText(3)"
        let change = try XCTUnwrap(repaint(old, new, edited: NSRange(location: 14, length: 1)))
        XCTAssertEqual(NSString(string: new).substring(with: change.range), "25")
        XCTAssertEqual(change.tokens, [LoomCodeToken(kind: .number, range: NSRange(location: 0, length: 2))])
    }

    func testAnOpenedCommentRepaintsEverythingAfterIt() throws {
        let old = "Text(1)\nText(2)", new = "Text(1)\n/*Text(2)"
        let change = try XCTUnwrap(repaint(old, new, edited: NSRange(location: 8, length: 2)))
        XCTAssertEqual(NSMaxRange(change.range), new.utf16.count)
        XCTAssertLessThanOrEqual(change.range.location, 8)
        XCTAssertGreaterThanOrEqual(change.range.location, 7)
    }

    func testRemovingEverythingRepaintsNothing() {
        XCTAssertNil(repaint("Text(1)", "", edited: NSRange(location: 0, length: 0)))
    }
}
