import XCTest
@testable import LoomTools

final class CodeTypingTests: XCTestCase {
    private func split(_ marked: String) -> (text: String, caret: Int) {
        let parts = marked.components(separatedBy: "|")
        return (parts.joined(), parts[0].utf16.count)
    }

    private func typed(_ key: Character, _ marked: String, _ language: LoomCodeTyping.Language = .loom) -> LoomCodeTyping.Key {
        let (text, caret) = split(marked)
        return LoomCodeTyping.typed(key, in: text, caret: caret, language: language)
    }

    func testBracketsAndQuotesComeInPairs() {
        XCTAssertEqual(typed("(", "Text|"), .pair("()"))
        XCTAssertEqual(typed("{", "שלום 👋 | "), .pair("{}"))
        XCTAssertEqual(typed("[", "a|b"), .plain)
        XCTAssertEqual(typed("(", "\"a|\""), .plain)
        XCTAssertEqual(typed("(", "\"a \\(b|)\""), .pair("()"))
        XCTAssertEqual(typed("(", "// a|"), .plain)
        XCTAssertEqual(typed("(", "// a|", .json), .pair("()"))
        XCTAssertEqual(typed("\"", "Text(|)"), .pair("\"\""))
        XCTAssertEqual(typed("\"", "Text(|a)"), .plain)
        XCTAssertEqual(typed("x", "Text(|)"), .plain)
    }

    func testAClosingKeySkipsTheOneThatIsThere() {
        XCTAssertEqual(typed(")", "Text(|)"), .skip)
        XCTAssertEqual(typed(")", "\"(|)\""), .plain)
        XCTAssertEqual(typed(")", "(|)", .plain), .skip)
        XCTAssertEqual(typed("\"", "\"a|\""), .skip)
        XCTAssertEqual(typed("\"", "\"a\\|\""), .plain)
        XCTAssertEqual(typed("\"", "\"a|\"", .json), .skip)
        XCTAssertEqual(typed("]", "Text(|)"), .plain)
    }

    func testAClosingKeyAloneOnItsLineMovesOut() {
        XCTAssertEqual(typed("}", "V {\n        |"), .outdent(NSRange(location: 4, length: 8), "    }"))
        XCTAssertEqual(typed("}", "V {\n  |"), .outdent(NSRange(location: 4, length: 2), "}"))
        XCTAssertEqual(typed("}", "V {\n|"), .plain)
        XCTAssertEqual(typed("}", "V {\n  a |"), .plain)
        XCTAssertEqual(typed("}", "\"\"\"\n    |"), .plain)
    }

    func testDeletingAnEmptyPairDeletesBoth() {
        func deletes(_ marked: String, _ language: LoomCodeTyping.Language = .loom) -> Bool {
            let (text, caret) = split(marked)
            return LoomCodeTyping.deletesPair(in: text, caret: caret, language: language)
        }
        XCTAssertTrue(deletes("a(|)"))
        XCTAssertTrue(deletes("\"|\""))
        XCTAssertFalse(deletes("\"|\"\""))
        XCTAssertTrue(deletes("\"|\"\"", .json))
        XCTAssertFalse(deletes("(|]"))
        XCTAssertFalse(deletes("\"(|)\""))
        XCTAssertTrue(deletes("\"(|)\"", .plain))
        XCTAssertFalse(deletes("|)"))
        XCTAssertFalse(deletes("(|"))
    }

    private func newline(_ marked: String, _ language: LoomCodeTyping.Language = .loom) -> [String] {
        let (text, caret) = split(marked), line = LoomCodeTyping.newline(in: text, caret: caret, language: language)
        return [line.text] + (line.caret.map { ["\($0)"] } ?? [])
    }

    func testANewLineKeepsTheIndentAndOpensBlocks() {
        XCTAssertEqual(newline("  a|"), ["\n  "])
        XCTAssertEqual(newline("\ta {|"), ["\n\t    "])
        XCTAssertEqual(newline("  a {  |  b"), ["\n      "])
        XCTAssertEqual(newline("  a {|}"), ["\n      \n  ", "7"])
        XCTAssertEqual(newline("// a {|}"), ["\n"])
        XCTAssertEqual(newline("// a {|}", .plain), ["\n    \n", "5"])
        XCTAssertEqual(newline("  👋(|)"), ["\n      \n  ", "7"])
        XCTAssertEqual(newline("  |  a"), ["\n  "])
    }

    func testANewLineEndsLikeTheOthers() {
        XCTAssertEqual(newline("a\r\nb|"), ["\r\n"])
        XCTAssertEqual(newline("a|\r\nb"), ["\r\n"])
        XCTAssertEqual(newline("a {|}\r\n"), ["\r\n    \r\n", "6"])
        XCTAssertEqual(newline("a\nb|"), ["\n"])
        XCTAssertEqual(newline("|"), ["\n"])
    }

    func testStringsCommentsAndInterpolationsAreKnown() {
        func context(_ marked: String, _ language: LoomCodeTyping.Language = .loom) -> LoomCodeTyping.Context {
            let (text, caret) = split(marked)
            return LoomCodeTyping.context(in: text, at: caret, language: language)
        }
        XCTAssertEqual(context("a \"👋|"), .quoted)
        XCTAssertEqual(context("a \"👋\"|"), .code)
        XCTAssertEqual(context("\"a\\|"), .literal)
        XCTAssertEqual(context("\"a\\\"|"), .quoted)
        XCTAssertEqual(context("\"\\(f(1)|"), .code)
        XCTAssertEqual(context("\"\\(f(1))|"), .quoted)
        XCTAssertEqual(context("\"\\(f(1))|", .json), .quoted)
        XCTAssertEqual(context("\"\"\"a|"), .literal)
        XCTAssertEqual(context("\"\"\"a|\"\"\""), .quoted)
        XCTAssertEqual(context("\"\"\"a\"|\"\""), .quoted)
        XCTAssertEqual(context("\"\"\"a\"\"\"|"), .code)
        XCTAssertEqual(context("// \"|"), .literal)
        XCTAssertEqual(context("// \"\n|"), .code)
        XCTAssertEqual(context("/* \"\n|"), .literal)
        XCTAssertEqual(context("/* \" */|"), .code)
        XCTAssertEqual(context("\"a\n|", .json), .code)
        XCTAssertEqual(context("\"a\n|"), .quoted)
        XCTAssertEqual(context("|\"a"), .code)
        XCTAssertEqual(context("\"a|", .plain), .quoted)
    }

    func testAnImportGoesBelowTheOthers() {
        func added(_ source: String) -> String {
            let new = LoomCodeTyping.libraryImport("p2d", in: source)
            return (source as NSString).replacingCharacters(in: NSRange(location: new.location, length: 0), with: new.text)
        }
        XCTAssertEqual(added(""), "import p2d\n")
        XCTAssertEqual(added("Text()"), "import p2d\nText()")
        XCTAssertEqual(added("// 👋\nimport a\n\nimport b\nText()\nimport c"), "// 👋\nimport a\n\nimport b\nimport p2d\nText()\nimport c")
        XCTAssertEqual(added("import a"), "import a\nimport p2d\n")
        XCTAssertEqual(added("import a\r\nimport b"), "import a\r\nimport b\r\nimport p2d\r\n")
        XCTAssertEqual(added("// a\r\nText()"), "import p2d\r\n// a\r\nText()")
    }

    func testTheCaretGoesWhereASnippetIsFilled() {
        XCTAssertEqual(LoomCodeTyping.caret(inside: "Text(\"\")"), 6)
        XCTAssertEqual(LoomCodeTyping.caret(inside: "Rect()"), 5)
        XCTAssertEqual(LoomCodeTyping.caret(inside: "frame(width: 10, tag: \"\")"), 13)
        XCTAssertEqual(LoomCodeTyping.caret(inside: "VStack {  }"), 9)
        XCTAssertEqual(LoomCodeTyping.caret(inside: "ForEach(a) {  }"), 13)
        XCTAssertNil(LoomCodeTyping.caret(inside: "accent"))
    }

    func testCommentsAreAddedAndRemovedForWholeBlocks() {
        for ending in ["\n", "\r\n", "\r"] {
            let block = ["  Text(\"🐈\")", "  ", "    // a", "    b", ""].joined(separator: ending)
            let marked = ["  // Text(\"🐈\")", "  ", "  //   // a", "  //   b", ""].joined(separator: ending)
            XCTAssertEqual(LoomCodeTyping.toggledComment(block), marked)
            XCTAssertEqual(LoomCodeTyping.toggledComment(marked), block)
        }
        XCTAssertEqual(LoomCodeTyping.toggledComment("//a\n//  b"), "a\n b")
        XCTAssertEqual(LoomCodeTyping.toggledComment(" \n"), " \n")
    }

    func testCompletionOpensAfterNamesAndTriggers() {
        XCTAssertEqual(["a", "_", "9", ".", "$", "\"", " ", "(", "👋"].map { LoomCodeTyping.canComplete($0, at: $0.utf16.count) }, [true, true, true, true, true, true, false, false, false])
        XCTAssertFalse(LoomCodeTyping.canComplete("a", at: 0))
        XCTAssertFalse(LoomCodeTyping.canComplete("a", at: 2))
    }
}
