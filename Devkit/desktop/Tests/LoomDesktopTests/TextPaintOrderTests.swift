@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class TextPaintOrderTests: XCTestCase {
    private let size = CGSize(width: 400, height: 120)

    private func open(_ body: String) throws -> Screen {
        try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.font(size: 40).padding(20)"), title: "", size: size, state: [:])
    }

    private func shot(_ body: String) throws -> Data {
        let screen = try open(body)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["order.loom", "--scale", "2", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func backgrounds(_ body: String) throws -> [LoomBackgroundFigure] {
        let screen = try open(body)
        screen.frame(size, scale: 2, time: 0)
        var label: Element?
        screen.change(0) { $0.root.forEachDescendant { if $0.kind == .text { label = $0 } } }
        return screen.type.placed(try XCTUnwrap(label)).backgrounds.map(\.figure)
    }

    func testABackgroundLiesBelowTheSpanBeforeItAndItsOwnLines() throws {
        for (before, after) in [("W👋", "🎉go"), ("AW", "Hi"), ("Ay", "👋🎉")] {
            let first = "Span(\"\(before)\").kerning(-12).underline()", next = "Span(\"\(after)\").kerning(-12).color(.green).underline()"
            let marked = "Text { \(first); \(next).background(.red, padding: 0) }", picture = try shot(marked), figures = try backgrounds(marked)
            guard figures.count == 1, case let .rounded(rect, radius) = figures[0] else { return XCTFail("\(figures)") }
            let box = """
            Rectangle().fill(.red).cornerRadius(\(Double(radius))).frame(width: \(Double(rect.width)), height: \(Double(rect.height))).offset(x: \(Double(rect.minX)), y: \(Double(rect.minY)))
            """
            let alone = "Text { \(first) }", both = "Text { \(first); \(next) }"
            XCTAssertNotEqual(try shot(box + "\n" + alone), try shot(alone + "\n" + box), "\(before) reaches into the background of \(after)")
            XCTAssertEqual(picture, try shot(box + "\n" + both), "\(before)\(after)")
            XCTAssertNotEqual(picture, try shot(both + "\n" + box), "a background on top is noticed")
        }
    }
}
