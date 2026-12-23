@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class TextMorphTests: XCTestCase {
    private final class Stage {
        let session: LoomLayoutSession
        let painter: Painter
        private let images: Images

        init(_ text: String, _ modifiers: String = ".animation(duration: 1, curve: \"linear\")") throws {
            prepareDesktopText()
            let document = try LoomCompiler.compile("state text = \"\(text)\"\nVStack(alignment: .leading) { Text(text).font(size: 16).contentTransition(\"textMorph\")\(modifiers) }")
            images = try Images(icons: nil, media: nil)
            let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
            session = LoomLayoutSession(document: document, measurer: type, trust: .app, visibleRowsOnly: true)
            painter = Painter(type: type, images: images, document: document)
            painter.changingNodes = document.contentTransitionNodes
        }

        @discardableResult
        func paint(_ text: String? = nil, at time: Double) -> Double? {
            if let text { session.runtime.set("text", .string(text)) }
            painter.type.sweep()
            let root = session.layout(in: CGSize(width: 400, height: 100))
            painter.time = time
            return painter.paint(root, size: CGSize(width: 400, height: 100), background: .clear)
        }

        func shown() throws -> ShownContent {
            var found: ShownContent?
            session.runtime.root.forEachDescendant { found = found ?? ($0.renderObject as? Look)?.changes }
            return try XCTUnwrap(found)
        }

        func placed() throws -> Typesetter.Placed {
            var text: Element?
            session.runtime.root.forEachDescendant { if $0.kind == .text { text = $0 } }
            return painter.type.placed(try XCTUnwrap(text))
        }

        func letters(at time: Double) throws -> [TextMorph.Letter] { try XCTUnwrap(shown().morph).letters(at: time) }
    }

    private func place(_ letter: TextMorph.Letter) -> Double { Double(letter.glyph.frame.minX + letter.offset.x) }

    private func check(_ old: String, _ new: String, kept: [Int: Int], line: UInt = #line) throws {
        let stage = try Stage(old)
        XCTAssertNil(stage.paint(at: 0), line: line)
        XCTAssertNil(try stage.shown().morph, line: line)
        let from = Dictionary(uniqueKeysWithValues: try XCTUnwrap(stage.placed().letters).map { ($0.location, $0) })
        XCTAssertNotNil(stage.paint(new, at: 1), line: line)
        let to = Dictionary(uniqueKeysWithValues: try XCTUnwrap(stage.placed().letters).map { ($0.location, $0) })
        for (time, share) in [(1.0, 0.0), (1.5, 0.5)] {
            stage.paint(at: time)
            let letters = try stage.letters(at: time).filter { $0.content.string == new }
            for (was, now) in kept {
                let a = try XCTUnwrap(from[was], line: line), b = try XCTUnwrap(to[now], line: line), letter = try XCTUnwrap(letters.first { $0.glyph.location == now }, line: line)
                XCTAssertEqual(place(letter), Double(a.frame.minX) * (1 - share) + Double(b.frame.minX) * share, accuracy: 0.01, "\(now) at \(time)", line: line)
                XCTAssertEqual(letter.opacity, 1, line: line)
            }
        }
        XCTAssertNil(stage.paint(at: 2.01), line: line)
        XCTAssertNil(try stage.shown().morph, line: line)
        let steps = stage.painter.contentSteps
        for frame in 1...10 { XCTAssertNil(stage.paint(at: 2.01 + Double(frame) / 60), line: line) }
        XCTAssertEqual(stage.painter.contentSteps, steps, line: line)
    }

    func testKeptLettersTravelToTheirNewPlaces() throws {
        try check("Follow", "Please Follow", kept: [0: 7, 1: 8, 2: 9, 3: 10, 4: 11, 5: 12])
        try check("bananas", "a bananas", kept: [0: 2, 1: 3, 2: 4, 3: 5, 4: 6, 5: 7, 6: 8])
    }

    func testEmojiAndRightToLeftLettersTravel() throws {
        try check("\u{1f44d}\u{1f3fd} yes", "oh \u{1f44d}\u{1f3fd} yes", kept: [0: 3, 5: 8, 6: 9, 7: 10])
        try check("שלום", "שלום עולם", kept: [0: 0, 1: 1, 2: 2, 3: 3])
        try check("مرحبا", "مرحبا بكم", kept: [0: 0, 1: 1, 2: 2, 3: 3, 4: 4])
    }

    func testAChangeDuringAChangeGoesOnFromWhatIsShown() throws {
        let stage = try Stage("to go")
        stage.paint(at: 0)
        stage.paint("ready to go", at: 1)
        stage.paint(at: 1.4)
        let before = try stage.letters(at: 1.4).filter { $0.content.string == "ready to go" }
        stage.paint("go", at: 1.4)
        let after = try stage.letters(at: 1.4).filter { $0.content.string == "go" }
        XCTAssertEqual(after.count, 2)
        for (new, old) in zip(after, before.suffix(2)) { XCTAssertEqual(place(new), place(old), accuracy: 0.01) }
    }

    func testReducedMotionAndDecoratedTextFade() throws {
        let calm = try Stage("one")
        calm.painter.reducesMotion = true
        calm.paint(at: 0)
        calm.paint("one two", at: 1)
        XCTAssertNil(try calm.shown().morph)
        XCTAssertNotNil(try calm.shown().swap)
        let empty = try Stage("")
        empty.paint(at: 0)
        empty.paint("one", at: 1)
        XCTAssertNil(try empty.shown().morph)
        XCTAssertNotNil(try empty.shown().swap)
    }

    func testWithoutAnAnimationTheMoveTakesTheTimeOfLoomUI() throws {
        let stage = try Stage("Follow", "")
        stage.paint(at: 0)
        stage.paint("Follow me", at: 1)
        XCTAssertNotNil(stage.paint(at: 1.26))
        XCTAssertNotNil(try stage.shown().morph)
        XCTAssertNil(stage.paint(at: 1.33))
        XCTAssertNil(try stage.shown().morph)
    }
}
