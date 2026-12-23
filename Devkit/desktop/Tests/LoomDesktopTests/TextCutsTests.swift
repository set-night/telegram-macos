import CLoomHost
import Foundation
@testable import LoomDesktop
import XCTest

final class TextCutsTests: XCTestCase {
    private let plain = Face(family: Palette.system, size: 13, weight: 400), bold = Face(family: Palette.system, size: 13, weight: 600)

    override func setUpWithError() throws {
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: image) }
        XCTAssertTrue(loom_host_capture(image.path, 16, 16, 1, { _, _, _, _ in }, { _, _, _, _, _, _ in }, { _, _, _, _, _ in }, { _, _, _ in }, { _ in false }))
    }

    private func typesetter() throws -> Typesetter {
        try Typesetter(palette: Palette(file: nil, name: "Day"), images: Images(icons: nil, media: nil))
    }

    private func facts(_ block: TextBlock) -> String {
        "\(block.lines) \(block.size) \(block.truncated) \(block.baselines) \(block.widths) "
            + (0..<block.lines).map { "\(block.start($0))-\(block.end($0)) \(block.x($0, block.end($0))) \(block.byte($0, 40))" }.joined(separator: " ")
    }

    func testOneTypesetterLaysTextOutLikeAFreshOneForEveryBlock() throws {
        let texts = ["A message about the build", "Сообщение о сборке 12%", "one\ntwo\r\nthree", "שלום 12 world", "👨🏽‍💻 e\u{301} 🇬🇧 ok", "字字字，字字", "office\u{a0}affine-fi", ""]
        let looks: [(Span) -> Span] = [
            { $0 }, { var span = $0; span.face = self.bold; return span }, { var span = $0; span.flags = 1; return span }, { var span = $0; span.flags = 6; return span },
            { var span = $0; span.kern = 1.5; return span }, { var span = $0; span.ink = Ink(1, 0, 0); return span }, { var span = $0; span.attachment = 22; return span },
            { var span = $0; span.gap = 4; return span },
        ]
        let shared = try typesetter()
        for text in texts {
            for first in looks.indices {
                for second in looks.indices {
                    let spans = [looks[first](Span(text: text, face: plain)), looks[second](Span(text: "fi " + text, face: plain))]
                    for width in [60.0, 111, 300, .infinity] {
                        for truncation in [Typesetter.Truncation.end, .middle, .balance] {
                            let key = Typesetter.Key(spans: spans, width: width, limit: truncation == .balance ? 0 : 2, truncation: truncation)
                            guard width == 111 || first == 0 else { continue }
                            XCTAssertEqual(facts(shared.block(key)), facts(try typesetter().block(key)), "\(text) \(first) \(second) \(width) \(truncation)")
                        }
                    }
                }
            }
        }
    }

    func testAWidthOrAColorDoesNotCutTheTextAgain() throws {
        let cuts = TextCuts(shaper: HostTextShaper())
        func spans(_ parts: [String], _ change: (inout Span) -> Void = { _ in }) -> [Span] {
            parts.enumerated().map { index, part in
                var span = Span(text: part, face: plain)
                if index == 1 { change(&span) }
                return span
            }
        }
        XCTAssertEqual(cuts.cut(spans(["one two three"])).text.string, "one two three")
        _ = cuts.cut(spans(["one ", "two", " three"]) { $0.ink = Ink(1, 0, 0); $0.flags = 6 })
        XCTAssertEqual(cuts.count, 1)
        for (index, change) in ([{ $0.flags = 1 }, { $0.kern = 1 }, { $0.face = self.bold }, { $0.attachment = 20 }, { $0.gap = 3 }] as [(inout Span) -> Void]).enumerated() {
            XCTAssertEqual(cuts.cut(spans(["one ", "two", " three"], change)).text.string, "one two three")
            XCTAssertEqual(cuts.count, index + 2)
        }
        _ = cuts.cut(spans(["e", "\u{301}"]))
        _ = cuts.cut(spans(["\u{e9}"]))
        XCTAssertEqual(cuts.count, 8)
    }

    func testKeptTextStaysWithinItsBudget() throws {
        let cuts = TextCuts(shaper: HostTextShaper())
        let long = String(repeating: "word ", count: TextCuts.capacity / 20 + 1)
        XCTAssertEqual(cuts.cut([Span(text: long, face: plain)]).breaker.length, long.utf16.count)
        XCTAssertEqual(cuts.count, 0)
        for index in 0..<200 {
            _ = cuts.cut([Span(text: String(repeating: "a", count: 1000) + "\(index)", face: plain)])
            XCTAssertLessThanOrEqual(cuts.count, TextCuts.capacity / 1000)
        }
        XCTAssertGreaterThan(cuts.count, 0)
    }
}
