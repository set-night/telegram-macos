@testable import ClientApp
import TelegramCore
import XCTest

final class ClientMarkupTests: XCTestCase {
    private func entity(_ range: Range<Int>, _ type: MessageTextEntityType) -> MessageTextEntity { MessageTextEntity(range: range, type: type) }

    func testMarksBecomeFormatting() {
        let made = ClientMarkup("**Sunday** at __eight__, `code` ~~no~~ ||shh||!")
        XCTAssertEqual(made.text, "Sunday at eight, code no shh!")
        XCTAssertEqual(made.entities, [entity(0 ..< 6, .Bold), entity(10 ..< 15, .Italic), entity(17 ..< 21, .Code), entity(22 ..< 24, .Strikethrough), entity(25 ..< 28, .Spoiler)])
    }

    func testCodeBlocksKeepTheirLanguage() {
        let made = ClientMarkup("See\n```swift\nlet a = 1\n```")
        XCTAssertEqual(made.text, "See\nlet a = 1")
        XCTAssertEqual(made.entities, [entity(4 ..< 13, .Pre(language: "swift"))])
        XCTAssertEqual(ClientMarkup("```a b\nc```").text, "a b\nc")
    }

    func testOtherTextStaysAsItIs() {
        for text in ["2 ** 3", "snake__case__name", "a * b", "** open", "👋 https://example.com/a__b__c", ""] { XCTAssertEqual(ClientMarkup(text).text, text) }
        XCTAssertEqual(ClientMarkup("  hi \n").text, "hi")
    }

    func testMarksInsideAQuoteAreRead() {
        let quote = MessageTextEntityType.BlockQuote(isCollapsed: false)
        XCTAssertEqual(ClientMarkup("a **b** `c`", [entity(0 ..< 11, quote)]).entities, [entity(0 ..< 5, quote), entity(2 ..< 3, .Bold), entity(4 ..< 5, .Code)])
    }

    func testLongTextIsSplitAtABlankLineALineOrASpace() {
        func lengths(_ text: String) -> [Int] { ClientMarkup.messages(text, []).map(\.text.utf16.count) }
        XCTAssertEqual(lengths(String(repeating: "a", count: 4096)), [4096])
        XCTAssertEqual(lengths(String(repeating: "a", count: 4097)), [4096, 1])
        XCTAssertEqual(lengths(String(repeating: "a", count: 4095) + "👋"), [4095, 2])
        for emoji in ["👨‍👩‍👧‍👦", "🇩🇪", "👋🏽"] {
            let size = emoji.utf16.count
            for lead in 1 ..< size { XCTAssertEqual(lengths(String(repeating: "a", count: 4096 - lead) + emoji), [4096 - lead, size]) }
            XCTAssertEqual(lengths(String(repeating: "a", count: 4096 - size) + emoji + "a"), [4096, 1])
        }
        XCTAssertEqual(lengths(String(repeating: "\u{200d}", count: 5000)).reduce(0, +), 5000)
        let words = String(repeating: "word ", count: 1000), lines = String(repeating: "a", count: 3000)
        XCTAssertEqual(lengths(words), [4094, 904])
        XCTAssertEqual(lengths(lines + "\n" + words), [3000, 4094, 904])
        XCTAssertEqual(lengths("start\n\n" + lines + "\n" + words), [5, 3000, 4094, 904])
        let parts = ClientMarkup.messages(lines + "\n**bold** " + String(repeating: "b", count: 2000), [entity(2990 ..< 3000, .Italic)])
        XCTAssertEqual(parts.map(\.entities), [[entity(2990 ..< 3000, .Italic)], [entity(0 ..< 4, .Bold)]])
        XCTAssertEqual(ClientMarkup.messages(" \n ", []), [])
    }

    func testFormattingThatWasThereMovesWithTheText() {
        let made = ClientMarkup("**👋 Mira** and Ada", [entity(5 ..< 9, .TextUrl(url: "https://example.com")), entity(16 ..< 19, .Italic)])
        XCTAssertEqual(made.text, "👋 Mira and Ada")
        XCTAssertEqual(made.entities, [entity(0 ..< 7, .Bold), entity(3 ..< 7, .TextUrl(url: "https://example.com")), entity(12 ..< 15, .Italic)])
        XCTAssertEqual(ClientMarkup("**a b**", [entity(0 ..< 4, .Italic)]).text, "**a b**")
    }
}
