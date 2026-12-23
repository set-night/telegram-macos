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

    func testFormattingThatWasThereMovesWithTheText() {
        let made = ClientMarkup("**👋 Mira** and Ada", [entity(5 ..< 9, .TextUrl(url: "https://example.com")), entity(16 ..< 19, .Italic)])
        XCTAssertEqual(made.text, "👋 Mira and Ada")
        XCTAssertEqual(made.entities, [entity(0 ..< 7, .Bold), entity(3 ..< 7, .TextUrl(url: "https://example.com")), entity(12 ..< 15, .Italic)])
        XCTAssertEqual(ClientMarkup("**a b**", [entity(0 ..< 4, .Italic)]).text, "**a b**")
    }
}
