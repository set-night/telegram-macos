@testable import LoomDesktop
import LoomCompiler
@testable import LoomCore
import XCTest

final class TextPathTests: XCTestCase {
    private let size = CGSize(width: 200, height: 200)

    private func spec(_ fields: [String: Value]) throws -> LoomTextPathSpec { try XCTUnwrap(LoomTextPathSpec(.record(LoomRecord(fields)))) }

    func testTheTextTravelsWithTheClock() throws {
        let run = TextPathRun(), moving = try spec(["speed": .double(18)])
        XCTAssertEqual(run.advance(moving, active: true, reducesMotion: false, at: 10).distance, 0)
        XCTAssertTrue(run.advance(moving, active: true, reducesMotion: false, at: 10).moving)
        XCTAssertEqual(run.advance(moving, active: true, reducesMotion: false, at: 12).distance, 36)
    }

    func testTheTextOfADelayedCopyTravelsBehind() throws {
        let run = TextPathRun(), moving = try spec(["speed": .double(10)])
        _ = run.advance(moving, active: true, reducesMotion: false, at: 0)
        for (now, first, second) in [(1.0, 10.0, 0.0), (3, 30, 10)] {
            XCTAssertEqual(Double(run.advance(moving, active: true, reducesMotion: false, at: now).distance), first)
            XCTAssertEqual(Double(run.advance(moving, active: true, reducesMotion: false, late: 2, at: now).distance), second)
        }
    }

    func testAnInactiveWindowPausesTheText() throws {
        let run = TextPathRun(), moving = try spec(["speed": .double(10)])
        _ = run.advance(moving, active: true, reducesMotion: false, at: 0)
        let paused = run.advance(moving, active: false, reducesMotion: false, at: 1)
        XCTAssertEqual(paused.distance, 10)
        XCTAssertFalse(paused.moving)
        XCTAssertEqual(run.advance(moving, active: true, reducesMotion: false, at: 50).distance, 10)
        XCTAssertEqual(run.advance(moving, active: true, reducesMotion: false, at: 51).distance, 20)
    }

    func testNewArgumentsAndReducedMotionReturnToTheOffset() throws {
        let run = TextPathRun(), moving = try spec(["speed": .double(10)]), wider = try spec(["speed": .double(10), "radius": .double(4)])
        _ = run.advance(moving, active: true, reducesMotion: false, at: 0)
        _ = run.advance(moving, active: true, reducesMotion: false, at: 1)
        XCTAssertEqual(run.advance(wider, active: true, reducesMotion: false, at: 2).distance, 0)
        XCTAssertEqual(run.advance(wider, active: true, reducesMotion: false, at: 3).distance, 10)
        let still = run.advance(wider, active: true, reducesMotion: true, at: 4)
        XCTAssertEqual(still.distance, 0)
        XCTAssertFalse(still.moving)
        XCTAssertFalse(run.advance(try spec([:]), active: true, reducesMotion: false, at: 5).moving)
    }

    private func shot(_ body: String, draw: ((Screen) -> Bool)? = nil) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.frame(width: 200, height: 200)"), title: "", size: size, state: [:])
        if let draw { screen.draw { [unowned screen] _, _, _ in draw(screen) } }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["path.loom", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    func testClustersKeepWholeGlyphsAndTheirShapedAdvances() throws {
        var drawn = false
        _ = try shot("Image(\"probe\").frame(width: 10, height: 10)") { screen in
            let face = screen.type.palette.face(FontSpec())
            for (text, starts) in [("a\u{301}b", [0, 3]), ("👩‍👩‍👧x", [0, 18]), ("אבג", [4, 2, 0])] {
                let block = screen.type.line(text, face, Ink(0, 0, 0)), clusters = block.pathClusters
                XCTAssertEqual(clusters.map(\.location), starts, text)
                XCTAssertEqual(clusters.reduce(0) { $0 + Double($1.advance) }, block.widths[0], accuracy: 0.01, text)
                XCTAssertTrue(zip(clusters, clusters.dropFirst()).allSatisfy { $0.x <= $1.x }, text)
            }
            let spaced = screen.type.block(Typesetter.Key(spans: [Span(text: "abc", face: face, kern: 5)], width: .infinity)), letters = spaced.pathClusters
            XCTAssertEqual(letters.count, 3)
            for letter in letters { XCTAssertEqual(Double(letter.x), spaced.x(0, letter.location), accuracy: 0.01) }
            for text in ["one two", "אחת שתים"] {
                let whole = screen.type.line(text, face, Ink(0, 0, 0))
                let wrapped = screen.type.block(Typesetter.Key(spans: [Span(text: text, face: face)], width: whole.widths[0] - 1))
                XCTAssertEqual(wrapped.lines, 2, text)
                let last = wrapped.pathClusters.map { Double($0.lineStart + $0.x + $0.advance) }.max() ?? 0
                XCTAssertEqual(last, whole.widths[0], accuracy: 1, text)
            }
            drawn = true
            return true
        }
        XCTAssertTrue(drawn)
    }

    private func ring(_ text: String, _ arguments: String?) -> String {
        "Text(\"\(text)\").font(size: 14).frame(width: 200, height: 200)" + (arguments.map { ".alongPath(\($0))" } ?? "")
    }

    func testTextIsSetOnItsPath() throws {
        for text in ["UQAddress", "שלום עולם", "سلام", "one 👋 two"] {
            let line = try shot(ring(text, nil)), top = try shot(ring(text, "rect: [20, 20, 160, 160], radius: 30"))
            XCTAssertNotEqual(line, top, text)
            XCTAssertNotEqual(top, try shot(ring(text, "rect: [20, 20, 160, 160], radius: 30, offset: 130")), text)
            XCTAssertNotEqual(top, try shot(ring(text, "rect: [20, 20, 160, 160], radius: 30, repeat: 2")), text)
            XCTAssertNotEqual(top, try shot(ring(text, "rect: [20, 20, 160, 160], radius: 30, anchor: \"center\", tracking: 3, inset: 4")), text)
        }
    }

    func testAFullTurnReturnsTheTextToItsPlace() throws {
        let length = 4 * 100 + 60 * Double.pi
        XCTAssertEqual(try shot(ring("Turn", "rect: [20, 20, 160, 160], radius: 30")), try shot(ring("Turn", "rect: [20, 20, 160, 160], radius: 30, offset: \(length)")))
    }
}
