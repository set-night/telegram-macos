import Foundation
import XCTest
@testable import LoomCore
#if canImport(AppKit) && canImport(CoreText)
import AppKit
import CoreText
#endif

final class TextFlowTests: XCTestCase {
    private final class FixedShaper: LoomTextShaper {
        var shaped: [String] = []
        var breaks: [Int]?
        var finalAdvance: CGFloat = 10

        func clusters(of text: String, style: LoomClusterStyle) -> [LoomGlyphCluster] {
            shaped.append(text)
            let end = text.utf16.count
            var location = 0
            return text.map { character in
                let length = character.utf16.count
                defer { location += length }
                let isRightToLeft = character.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) }
                let advance = location + length == end ? finalAdvance : 10
                return LoomGlyphCluster(range: NSRange(location: location, length: length), advance: advance, rightToLeft: isRightToLeft)
            }
        }

        func lineBreaks(in text: String) -> [Int]? { breaks }
    }

    private let shaper = FixedShaper()

    #if canImport(AppKit) && canImport(CoreText)
    private let font = LoomFont.systemFont(ofSize: 13)
    #else
    private let font = LoomFont(name: "Fixed", size: 13, ascender: 12, descender: -3, capHeight: 9)
    #endif

    private func breaker(_ text: String) -> LoomClusterBreaker {
        LoomClusterText([.init(text, style: LoomClusterStyle(font: font))], shaper: shaper).breaker()
    }

    private func last(_ text: String, from start: Int = 0, width: CGFloat, _ truncation: LoomTextTruncation) -> (shown: String, cut: Range<Int>?) {
        let breaker = breaker(text)
        let count = breaker.count(at: start, width: width)
        let line = breaker.lastLine(at: start, count: count, width: width, truncation: truncation) { self.breaker("…").rest(at: 0) }.line
        let shown = line.glyphs.map { $0.isToken ? "…" : (text as NSString).substring(with: $0.range) }.joined()
        return (shown, line.cut)
    }

    func testFlowWrapsIndentsAndStopsAtTheLimit() {
        let breaker = breaker("one two three four")
        var flow = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: 75)
        flow.wrap(breaker, breakWidth: 75, indent: 20, limit: 2) { start, count, width in
            breaker.lastLine(at: start, count: count, width: width, truncation: .end) { self.breaker("…").rest(at: 0) }
        }
        XCTAssertEqual(flow.lines.map(\.characterRange), [NSRange(location: 0, length: 4), NSRange(location: 4, length: 14)])
        XCTAssertEqual(flow.origins, [CGPoint(x: 20, y: 13), CGPoint(x: 0, y: 29)])
        XCTAssertTrue(flow.truncated)
        XCTAssertEqual(flow.lines[1].cut, 10..<18)
        XCTAssertEqual(flow.truncationSource?.metrics.width, 140)
        XCTAssertEqual(flow.size, CGSize(width: 70, height: 32))
        var clipped = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(ascent: 12, descent: 3, fixedHeight: 20), width: 45)
        clipped.wrap(breaker, breakWidth: 45, limit: 1, clips: true) { _, _, _ in XCTFail("A clipped line is not shortened"); return (breaker.rest(at: 0), breaker.rest(at: 0)) }
        XCTAssertTrue(clipped.truncated)
        XCTAssertNil(clipped.lines[0].cut)
        XCTAssertEqual(clipped.origins, [CGPoint(x: 0, y: 14.5)])
        clipped.align(.end)
        XCTAssertEqual(clipped.origins[0].x, 0)
        let empty = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: 45)
        XCTAssertEqual(empty.size, CGSize(width: 0, height: 16))
    }

    func testBalancedTextIsFoundInABoxOfAnyWidth() {
        let text = "one two three four five six", breaker = breaker(text)
        func lines(_ width: CGFloat) -> Int {
            var start = 0, lines = 0
            while start < text.count {
                start += breaker.count(at: start, width: width)
                lines += 1
            }
            return lines
        }
        for tenths in 300...2800 {
            let width = CGFloat(tenths) / 10, balanced = breaker.balancedWidth(width)
            XCTAssertLessThanOrEqual(balanced, width)
            XCTAssertEqual(lines(balanced), lines(width), "\(width) -> \(balanced)")
        }
    }

    func testTheLastLineShortensLikeCoreText() {
        XCTAssertEqual(last("one two three", width: 55, .end).shown, "one…")
        XCTAssertEqual(last("one two three", width: 55, .end).cut, 3..<13)
        XCTAssertEqual(last("one two three", width: 65, .start).shown, "…three")
        XCTAssertEqual(last("one two three", width: 75, .start).cut, 0..<8)
        XCTAssertEqual(last("abcdefgh", width: 60, .middle).shown, "ab…gh")
        XCTAssertEqual(last("ab\ncd", width: 200, .end).shown, "ab…")
        XCTAssertEqual(last("ab \ncd", width: 200, .end).cut, 2..<3)
        XCTAssertEqual(last("abcdef\ngh", width: 45, .end).shown, "abc…")
        XCTAssertEqual(last("x\nab\ncd", from: 2, width: 200, .end).cut, 4..<4)
        XCTAssertNil(last("abc", width: 5, .end).cut)
        XCTAssertEqual(last("abc", width: 5, .end).shown, "a")
    }

    func testBreakingInsideAWordFitsTheFinalFormOfTheLastGlyph() {
        shaper.finalAdvance = 18
        let text = breaker("abcdef")
        var flow = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: 30)
        flow.wrap(text, breakWidth: 30) { _, _, _ in fatalError() }
        XCTAssertEqual(flow.lines.map { $0.characterRange.length }, [2, 2, 2])
        XCTAssertEqual(flow.lines.map(\.flowWidth), [28, 28, 28])
    }

    func testRunsThatOnlyDifferInInkAreShapedTogether() {
        var struck = LoomClusterStyle(font: font), wide = LoomClusterStyle(font: font), image = LoomClusterStyle(font: font), other = LoomClusterStyle(font: font)
        struck.strikethrough = true
        wide.kern = 2
        image.attachment = 24
        other.face = 1
        let text = LoomClusterText([.init("ab", style: LoomClusterStyle(font: font)), .init("cd", style: struck), .init("ef", style: wide),
                                    .init("🙂x", style: image), .init("gh", style: other)], shaper: shaper)
        let line = text.breaker().rest(at: 0)
        XCTAssertEqual(shaper.shaped, ["abcd", "ef", "gh"])
        XCTAssertEqual(line.glyphs.map(\.style.strikethrough), [false, false, true, true, false, false, false, false, false])
        XCTAssertEqual(line.glyphs[6].range, NSRange(location: 6, length: 3))
        XCTAssertEqual(line.metrics.width, 104)
    }

    func testReusedLineKeepsItsDirectionWhenWrappingResumes() {
        let text = breaker("אבhello")
        var flow = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: 75)
        flow.reuse([text.line(at: 0, count: 2)], next: 2)
        flow.wrap(text, breakWidth: 75) { start, _, _ in
            let line = text.rest(at: start)
            return (line, line)
        }
        flow.align(.start, natural: true)
        XCTAssertEqual(flow.lines.map(\.characterRange), [NSRange(location: 0, length: 2), NSRange(location: 2, length: 5)])
        XCTAssertEqual(flow.origins, [CGPoint(x: 30, y: 13), CGPoint(x: 0, y: 29)])
    }

    func testAForcedBreakAdvancesByAWholeClusterEvenWithoutRoom() {
        let text = "A👨🏽‍💻e\u{301}🇬🇧B"
        let breaker = breaker(text)
        for width: CGFloat in [-1, 0, 1] {
            var flow = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: width)
            flow.wrap(breaker, breakWidth: width) { _, _, _ in fatalError() }
            XCTAssertEqual(flow.lines.map { $0.characterRange.length }, text.map { $0.utf16.count })
        }
    }

    func testTheShaperCanChooseTheBreaks() {
        shaper.breaks = [3, 6]
        let breaker = breaker("abcdef")
        XCTAssertEqual(breaker.count(at: 0, width: 45), 3)
        XCTAssertEqual(breaker.count(at: 3, width: 45), 3)
        XCTAssertEqual(shaper.shaped, ["abcdef"])
        XCTAssertEqual(breaker.balancedWidth(45), 30)
    }

    func testACutInsideARunShapesOnlyThePieceOfTheLine() {
        let first = LoomClusterStyle(font: font)
        var second = first
        second.underline = true
        let text = LoomClusterText([.init("a👨🏽‍💻b", style: first), .init("cd", style: second)], shaper: shaper)
        let breaker = text.breaker()
        XCTAssertEqual(shaper.shaped, ["a👨🏽‍💻bcd"])
        XCTAssertEqual(breaker.line(at: 8, count: 2).glyphs.map(\.style.underline), [false, true])
        XCTAssertEqual(breaker.line(at: 9, count: 2).glyphs.map(\.range), [NSRange(location: 9, length: 1), NSRange(location: 10, length: 1)])
        XCTAssertEqual(breaker.line(at: 1, count: 7).glyphs.map(\.range), [NSRange(location: 1, length: 7)])
        XCTAssertEqual(shaper.shaped, ["a👨🏽‍💻bcd", "bc", "cd", "👨🏽‍💻"])
    }

    func testAGapWidensTheLastClusterOfItsRun() {
        var padded = LoomClusterStyle(font: font), image = LoomClusterStyle(font: font)
        padded.gap = 4
        image.attachment = 24
        image.gap = 3
        let text = LoomClusterText([.init("ab", style: padded), .init("cd", style: LoomClusterStyle(font: font)), .init("x", style: image)], shaper: shaper)
        XCTAssertEqual(text.breaker().rest(at: 0).glyphs.map(\.advance), [10, 14, 10, 10, 27])
        XCTAssertEqual(text.breaker().line(at: 0, count: 1).glyphs.map(\.advance), [10])
        XCTAssertEqual(shaper.shaped, ["abcd", "abcd", "a"])
    }

    func testBreaksFollowTheLastCharacterOfACluster() {
        for (text, width, counts) in [("ab\r\ncd", 45, [4, 2]), ("ab\u{2028}cd", 45, [3, 2]), ("字字𠮷字", 25, [2, 3]), ("字字。", 25, [1, 2]), ("ab-cd", 45, [3, 2]),
                                      ("ab-12", 45, [4, 1]), ("ab\u{a0}cd ef", 65, [6, 2]), ("x字\u{fe00}cc", 35, [4, 1]), ("x𠮷yyy", 35, [3, 3])] as [(String, CGFloat, [Int])] {
            let breaker = breaker(text)
            var start = 0, found: [Int] = []
            while start < breaker.length {
                found.append(breaker.count(at: start, width: width))
                start += found.last!
            }
            XCTAssertEqual(found, counts, text.debugDescription)
        }
    }

    func testLinesWithoutRightToLeftLettersKeepTheirOrder() {
        let text = "a 12% (b), €5 °+ 7"
        let line = breaker(text).rest(at: 0)
        XCTAssertEqual(line.glyphs.map(\.range.location), Array(0..<text.utf16.count))
        XCTAssertEqual(line.glyphs.map(\.x), (0..<text.utf16.count).map { CGFloat($0) * 10 })
        XCTAssertFalse(line.containsRightToLeft)
        XCTAssertEqual(last("a 12% (b)", width: 65, .middle).shown, "a …b)")
        let mixed = breaker("ab אב 12 cd").rest(at: 0)
        XCTAssertEqual(mixed.glyphs.map(\.range.location), [0, 1, 2, 6, 7, 5, 4, 3, 8, 9, 10])
        XCTAssertEqual(breaker("אב 12").rest(at: 0).glyphs.map(\.range.location), [3, 4, 2, 1, 0])
        XCTAssertEqual((0...11).map { mixed.caret(at: $0).primary }, [0, 10, 20, 80, 70, 60, 30, 40, 80, 90, 100, 110])
        let wrapped = breaker("אב 12, cd.").line(at: 3, count: 7)
        XCTAssertEqual(wrapped.glyphs.map(\.range.location), [9, 7, 8, 6, 5, 3, 4])
        XCTAssertEqual(wrapped.glyphs.map(\.isRightToLeft), [true, false, false, true, true, false, false])
    }

    func testEveryCharacterKeepsItsKind() {
        final class ScalarShaper: LoomTextShaper {
            func clusters(of text: String, style: LoomClusterStyle) -> [LoomGlyphCluster] {
                var location = 0
                return text.unicodeScalars.map { scalar in
                    let length = scalar.value > 0xFFFF ? 2 : 1
                    defer { location += length }
                    return LoomGlyphCluster(range: NSRange(location: location, length: length), advance: 10)
                }
            }
        }
        func direction(_ scalar: Unicode.Scalar) -> LoomClusterLine.Direction {
            switch scalar.value {
            case 0x2B...0x2F, 0x3A, 0xA0: return .numberSeparator
            case 0x23...0x25, 0xB0: return .numberSign
            default: break
            }
            if scalar.properties.isAlphabetic { return .leftToRight }
            if scalar.properties.numericType != nil { return .number }
            return scalar.properties.generalCategory == .currencySymbol ? .numberSign : .neutral
        }
        let scalars = (UInt32(0)...0x1FFFF).compactMap(Unicode.Scalar.init)
        var text = ""
        text.unicodeScalars.append(contentsOf: scalars)
        let line = LoomClusterText([.init(text, style: LoomClusterStyle(font: font))], shaper: ScalarShaper()).breaker().rest(at: 0)
        XCTAssertEqual(line.clusters.count, scalars.count)
        let wrong = zip(line.clusters, scalars).filter { $0.direction != direction($1) || $0.isWhitespace != $1.properties.isWhitespace }
        XCTAssertEqual(wrong.map { String($1.value, radix: 16) }, [])
    }

    #if canImport(AppKit) && canImport(CoreText)
    private final class CoreTextShaper: LoomTextShaper {
        func clusters(of text: String, style: LoomClusterStyle) -> [LoomGlyphCluster] {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: style.font]))
            let source = text as NSString, runs = line.directionRuns
            return line.clusters(in: source).map { cluster in
                LoomGlyphCluster(range: source.rangeOfComposedCharacterSequence(at: cluster.location), advance: cluster.extent.maxX - cluster.extent.minX,
                                 rightToLeft: runs.contains { $0.isRightToLeft && NSLocationInRange(cluster.location, $0.range) })
            }.sorted { $0.range.location < $1.range.location }
        }
    }

    private let texts = [
        "Plain text that is long enough to wrap onto a second and a third line, so that layout is visible.",
        "Read well-known words (twice), then stop: 12.45, 3/4 and 50% are numbers.",
        "one  two   three    four     five",
        "First paragraph is short\nSecond one is longer than the first\n\nLast",
        "日本語のテキストは単語の間に空白がなくても折り返します",
        "Family 👩‍👩‍👧 and 👋🏽 stay whole in résumé lines",
        "Donaudampfschifffahrtsgesellschaftskapitän",
        "שלום עולם זה טקסט ארוך מספיק כדי לעבור שורה",
    ]

    func testPortableLinesMatchCoreText() {
        for text in texts {
            let string = NSAttributedString(string: text, attributes: [.font: font])
            let native = LoomTypesetter.Breaker(CTTypesetterCreateWithAttributedString(string), length: string.length)
            let portable = LoomClusterText([.init(text, style: LoomClusterStyle(font: font))], shaper: CoreTextShaper()).breaker()
            for width in stride(from: 40, through: 400, by: 7) {
                var left = LoomTextFlow<CTLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: CGFloat(width))
                var right = LoomTextFlow<LoomClusterLine>(grid: LoomLineGrid(height: 15, spacing: 1), width: CGFloat(width))
                left.wrap(native, breakWidth: CGFloat(width)) { _, _, _ in fatalError() }
                right.wrap(portable, breakWidth: CGFloat(width)) { _, _, _ in fatalError() }
                XCTAssertEqual(right.lines.map(\.characterRange), left.lines.map(\.characterRange), "\(text) \(width)")
                XCTAssertEqual(right.size.width, left.size.width, accuracy: 1, "\(text) \(width)")
            }
        }
    }

    func testPortableTruncationMatchesCoreText() {
        let modes: [(LoomTextTruncation, CTLineTruncationType)] = [(.end, .end), (.start, .start), (.middle, .middle)]
        for text in texts where !text.contains("\n") {
            let attributes: [NSAttributedString.Key: Any] = [.font: font]
            let native = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
            let shaper = CoreTextShaper(), style = LoomClusterStyle(font: font)
            let portable = LoomClusterText([.init(text, style: style)], shaper: shaper).breaker()
            for width in stride(from: 40, through: 400, by: 7) where native.flowWidth >= CGFloat(width) {
                for (mode, type) in modes {
                    let expected = CTLineCreateTruncatedLine(native, Double(width), type, token)!
                    let line = portable.lastLine(at: 0, count: 1, width: CGFloat(width), truncation: mode) {
                        LoomClusterText([.init("…", style: style)], shaper: shaper).breaker().rest(at: 0)
                    }.line
                    let letter: CGFloat = 16, isRightToLeft = expected.containsRightToLeft
                    XCTAssertEqual(line.flowWidth, expected.flowWidth, accuracy: mode == .middle ? letter * 2 : isRightToLeft ? letter : 1, "\(mode) \(width) \(text)")
                    XCTAssertLessThanOrEqual(line.flowWidth, CGFloat(width), "\(mode) \(width) \(text)")
                    XCTAssertEqual(line.cut?.lowerBound == 0, mode == .start)
                    XCTAssertEqual(line.cut?.upperBound == text.utf16.count, mode == .end)
                }
            }
        }
    }
    #endif
}
