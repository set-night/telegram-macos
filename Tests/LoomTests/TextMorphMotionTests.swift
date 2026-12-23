import LoomCore
import LoomGeometry
import XCTest

final class TextMorphMotionTests: XCTestCase {
    private typealias Morph = LoomTextMorph<String>

    private let linear = LoomCurve(kind: .timing("linear"), duration: 0.4, delay: 0)

    private func glyphs(_ text: String, style: Int = 0) -> [TextMorphGlyph] {
        TextMorphDiff.graphemes(text as NSString).enumerated().filter { $0.element.kind != .space }.map { i, letter in
            TextMorphGlyph(location: letter.location, line: 0, ink: CGPoint(x: CGFloat(i) * 10, y: 12), frame: CGRect(x: CGFloat(i) * 10, y: 0, width: 10, height: 16), style: style)
        }
    }

    private func change(_ morph: inout Morph, _ old: String, _ new: String, style: Int = 0, shift: CGPoint = .zero, at time: Double) {
        morph.change(from: (old, glyphs(old)), to: (new, glyphs(new, style: style)), pairs: TextMorphDiff.pairs(old as NSString, new as NSString), shift: shift, lines: 1, curve: linear, at: time)
    }

    private func places(_ morph: Morph, _ text: String, at time: Double) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: morph.letters(at: time).filter { $0.content == text }.map { ($0.glyph.location, Double($0.glyph.frame.minX + $0.offset.x)) })
    }

    func testAKeptLetterIsHalfwayBetweenItsPlacesAndOthersFade() throws {
        var morph = Morph()
        change(&morph, "to go", "ready to go", at: 1)
        XCTAssertEqual(places(morph, "ready to go", at: 1), [6: 0, 7: 10, 9: 30, 10: 40])
        let half = places(morph, "ready to go", at: 1.2)
        for (location, x) in [(6, 30.0), (7, 40), (9, 60), (10, 70)] { XCTAssertEqual(try XCTUnwrap(half[location]), x, accuracy: 1e-9) }
        XCTAssertTrue(morph.letters(at: 1.2).allSatisfy { $0.opacity == 1 || $0.glyph.location < 5 })
        XCTAssertTrue(morph.isRunning(at: 1.39))
        XCTAssertFalse(morph.isRunning(at: 1.5))
        let end = morph.letters(at: 1.5)
        XCTAssertEqual(end.map(\.glyph), glyphs("ready to go"))
        XCTAssertTrue(end.allSatisfy { $0.offset == .zero && $0.scale == 1 && $0.opacity == 1 })
    }

    func testARepeatedLetterIsUsedOnce() {
        var morph = Morph()
        change(&morph, "bananas", "banana", at: 0)
        let start = morph.letters(at: 0)
        XCTAssertEqual(start.filter { $0.content == "banana" }.map(\.glyph.location), [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(start.filter { $0.content == "bananas" }.count, 1)
        XCTAssertEqual(Set(start.map { $0.glyph.frame.minX + $0.offset.x }).count, 7)
    }

    func testAnEmojiAndAMarkStayWhole() {
        let family = "\u{1f468}\u{200d}\u{1f469}\u{200d}\u{1f467}"
        var morph = Morph()
        change(&morph, "\(family) cafe\u{301}", "hey \(family) cafe\u{301}", at: 0)
        XCTAssertEqual(places(morph, "hey \(family) cafe\u{301}", at: 0).count, 5)
        XCTAssertEqual(places(morph, "hey \(family) cafe\u{301}", at: 0)[4], 0)
    }

    func testAChangeDuringAChangeStartsFromWhatIsShown() throws {
        var morph = Morph()
        change(&morph, "to go", "ready to go", at: 0)
        let before = Dictionary(uniqueKeysWithValues: morph.letters(at: 0.15).filter { $0.content == "ready to go" }.map { ($0.glyph.location, $0) })
        change(&morph, "ready to go", "go", at: 0.15)
        let after = morph.letters(at: 0.15)
        for (location, was) in [(0, 9), (1, 10)] {
            let old = try XCTUnwrap(before[was]), new = try XCTUnwrap(after.first { $0.content == "go" && $0.glyph.location == location })
            XCTAssertEqual(Double(new.glyph.frame.minX + new.offset.x), Double(old.glyph.frame.minX + old.offset.x), accuracy: 1e-9)
            XCTAssertEqual(new.opacity, old.opacity)
        }
        for (location, old) in before where location < 9 {
            let new = try XCTUnwrap(after.first { $0.content == "ready to go" && $0.glyph.location == location })
            XCTAssertEqual(new.offset, old.offset)
            XCTAssertEqual(new.opacity, old.opacity, accuracy: 1e-9)
            XCTAssertEqual(new.scale, old.scale, accuracy: 1e-9)
        }
        XCTAssertFalse(morph.isRunning(at: 0.7))
    }

    func testALetterThatLooksDifferentDissolvesOnTheWay() {
        var morph = Morph()
        change(&morph, "go", "a go", style: 1, at: 0)
        let start = morph.letters(at: 0)
        XCTAssertEqual(start.map(\.content), ["go", "go"])
        let half = morph.letters(at: 0.2).filter { $0.glyph.frame.width == 10 && ($0.content == "go" || $0.glyph.location > 0) }
        XCTAssertEqual(half.map { $0.glyph.frame.minX + $0.offset.x }, [10, 20, 10, 20])
        XCTAssertEqual(half[0].opacity + half[2].opacity, 1, accuracy: 1e-9)
    }

    func testAMovedViewLeavesItsLettersInPlace() {
        var morph = Morph()
        change(&morph, "go", "go on", shift: CGPoint(x: -20, y: 5), at: 0)
        let start = morph.letters(at: 0)
        XCTAssertEqual(start.map(\.offset), [CGPoint(x: -20, y: 5), CGPoint(x: -20, y: 5)])
    }

    func testANewLayoutOfTheSameTextGoesOnWithTheMove() {
        var morph = Morph()
        change(&morph, "to go", "ready to go", at: 0)
        XCTAssertFalse(morph.replace("go", glyphs("go")))
        XCTAssertTrue(morph.replace("READY", glyphs("ready to go")))
        XCTAssertEqual(places(morph, "READY", at: 0), [6: 0, 7: 10, 9: 30, 10: 40])
    }
}
