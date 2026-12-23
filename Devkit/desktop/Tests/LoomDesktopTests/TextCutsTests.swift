import Foundation
import LoomCore
@testable import LoomDesktop
import XCTest

final class TextCutsTests: XCTestCase {
    private let plain = Face(family: Palette.system, size: 13, weight: 400), bold = Face(family: Palette.system, size: 13, weight: 600)
    private let texts = ["A message about the build", "Сообщение о сборке 12%", "one\ntwo\r\nthree", "שלום 12 world", "👨🏽‍💻 e\u{301} 🇬🇧 ok", "字字字，字字", "office\u{a0}affine-fi", ""]
    private var looks: [(inout Span) -> Void] {
        [{ _ in }, { $0.face = self.bold }, { $0.flags = 1 }, { $0.flags = 6 }, { $0.kern = 1.5 }, { $0.ink = Ink(1, 0, 0) }, { $0.attachment = 22 }, { $0.gap = 4 }]
    }

    override func setUp() { prepareDesktopText() }

    private func typesetter() throws -> Typesetter {
        try Typesetter(palette: Palette(file: nil, name: "Day"), images: Images(icons: nil, media: nil))
    }

    private func span(_ text: String, _ look: (inout Span) -> Void = { _ in }) -> Span {
        var span = Span(text: text, face: plain)
        look(&span)
        return span
    }

    private func facts(_ block: TextBlock) -> String {
        "\(block.lines) \(block.size) \(block.truncated) \(block.baselines) \(block.widths) "
            + (0..<block.lines).map { "\(block.start($0))-\(block.end($0)) \(block.x($0, block.end($0))) \(block.byte($0, 40))" }.joined(separator: " ")
    }

    func testOneTypesetterLaysTextOutLikeAFreshOneForEveryBlock() throws {
        let shared = try typesetter()
        for text in texts {
            for first in looks.indices {
                for second in looks.indices {
                    let spans = [span(text, looks[first]), span("fi " + text, looks[second])]
                    for width in [60.0, 111, 300, .infinity] where width == 111 || first == 0 {
                        for truncation in [Typesetter.Truncation.end, .middle, .balance] {
                            let key = Typesetter.Key(spans: spans, width: width, limit: truncation == .balance ? 0 : 2, truncation: truncation)
                            XCTAssertEqual(facts(shared.block(key)), facts(try typesetter().block(key)), "\(text) \(first) \(second) \(width) \(truncation)")
                        }
                    }
                }
            }
        }
    }

    func testJoinedSpansAreCutLikeSeparateOnes() {
        let shaper = HostTextShaper(), cuts = TextCuts(shaper: shaper)
        func glyphs(_ breaker: LoomClusterBreaker) -> [String] {
            breaker.rest(at: 0).glyphs.map { "\($0.range) \($0.x) \($0.advance) \($0.isRightToLeft) \($0.style.face)" }
        }
        for text in texts {
            for first in looks.indices {
                for second in looks.indices {
                    let spans = [span(text, looks[first]), span("fi " + text, looks[second]), span("e"), span("\u{301}") { $0.ink = Ink(1, 0, 0) }]
                    let apart = LoomClusterText(spans.map { span in
                        .init(span.text, style: shaper.style(span.face, italic: span.flags & 1 != 0, kern: span.kern, attachment: span.attachment, gap: span.gap))
                    }, shaper: shaper)
                    XCTAssertEqual(glyphs(cuts.cut(spans).breaker), glyphs(apart.breaker()), "\(text) \(first) \(second)")
                }
            }
        }
    }

    func testAWidthOrAColorDoesNotCutTheTextAgain() throws {
        let type = try typesetter()
        let highlighted = [span("one "), span("two") { $0.ink = Ink(1, 0, 0); $0.flags = 6 }, span(" three")]
        for spans in [[span("one two three")], highlighted] {
            for width in [30.0, 60, .infinity] { _ = type.block(.init(spans: spans, width: width)) }
        }
        XCTAssertEqual(type.blocks.count, 6)
        XCTAssertEqual(type.cuts.known.count, 1)
    }

    func testEverythingThatShapesTheTextIsInItsKey() {
        let cuts = TextCuts(shaper: HostTextShaper())
        let changes: [(inout Span) -> Void] = [{ _ in }, { $0.flags = 1 }, { $0.kern = 1 }, { $0.face.size = 20 }, { $0.attachment = 20 }, { $0.gap = 3 },
                                               { $0.text = "e\u{301}" }, { $0.text = "\u{e9}" }]
        for _ in 0..<2 {
            for change in changes {
                let last = span("two", change)
                XCTAssertTrue(cuts.cut([Span(text: "one ", face: bold), last]).text.string.utf8.elementsEqual(("one " + last.text).utf8))
            }
        }
        XCTAssertEqual(cuts.known.count, changes.count)
    }

    func testAQuoteTitleChangesItsBoxAndNotTheCutOfItsText() throws {
        let shared = try typesetter(), text = "a quoted message", long = "A long title over a short quote"
        func block(_ type: Typesetter, _ header: String?) -> TextBlock {
            var quote = LoomQuote(id: "q", color: .token("accent"))
            quote.header = header
            let quoted = Quoted(range: NSRange(location: 0, length: text.utf16.count), quote: quote, title: header.map { span($0) })
            return type.block(.init(spans: [span(text)], quotes: [quoted], width: 300))
        }
        for header in [nil, "Ann", long] {
            let kept = block(shared, header), fresh = block(try typesetter(), header)
            XCTAssertEqual(facts(kept), facts(fresh))
            XCTAssertEqual(kept.quotes.map(\.frame), fresh.quotes.map(\.frame))
            XCTAssertEqual(kept.quotes.map { $0.title.map(facts) }, fresh.quotes.map { $0.title.map(facts) })
            XCTAssertEqual(kept.quotes.first?.title?.end(0), header?.utf8.count)
        }
        XCTAssertGreaterThan(block(shared, long).quotes[0].frame.width, block(shared, "Ann").quotes[0].frame.width)
        XCTAssertEqual(Set(shared.cuts.known.keys.map { $0.map(\.text).joined() }), [text, "Ann", long])
        XCTAssertEqual(shared.cuts.known.count, 3)
    }

    func testSecretTextIsNotKept() throws {
        let type = try typesetter(), word = [span("abandon")]
        let secret = facts(type.block(.init(spans: word, width: 60, secret: true)))
        XCTAssertTrue(type.cuts.known.isEmpty)
        XCTAssertEqual(facts(type.block(.init(spans: word, width: 60))), secret)
        XCTAssertEqual(facts(type.block(.init(spans: word, width: 60, secret: true))), secret)
        _ = type.block(.init(spans: [span("ability")], width: 60, secret: true))
        XCTAssertEqual(type.cuts.known.keys.map { $0.map(\.text) }, [["abandon"]])
        XCTAssertTrue(type.cuts.kept.isEmpty)
    }

    func testKeptTextStaysWithinItsBudget() {
        let cuts = TextCuts(shaper: HostTextShaper())
        let long = String(repeating: "word ", count: TextCuts.capacity / 20 + 1)
        XCTAssertEqual(cuts.cut([span(long)]).breaker.length, long.utf16.count)
        XCTAssertTrue(cuts.known.isEmpty)
        for index in 0..<100 {
            _ = cuts.cut([span(String(repeating: "a", count: 1000) + "\(index)")])
            for generation in [cuts.known, cuts.kept] {
                XCTAssertLessThanOrEqual(generation.values.reduce(0) { $0 + $1.text.length }, TextCuts.capacity)
            }
        }
        XCTAssertEqual(cuts.kept.count, TextCuts.capacity / 1002)
    }
}
