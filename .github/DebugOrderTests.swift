@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class DebugOrderTests: XCTestCase {
    private let size = CGSize(width: 400, height: 120)

    private func open(_ body: String) throws -> Screen {
        try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.font(size: 40).padding(20)"), title: "", size: size, state: [:])
    }

    private func shot(_ body: String, _ name: String) throws -> Data {
        let file = URL(fileURLWithPath: ProcessInfo.processInfo.environment["OUT"]!).appendingPathComponent(name + ".png")
        XCTAssertTrue(try Desktop.run(try open(body), Options(["order.loom", "--scale", "2", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func placed(_ body: String) throws -> Typesetter.Placed {
        let screen = try open(body)
        screen.frame(size, scale: 2, time: 0)
        var label: Element?
        screen.change(0) { $0.root.forEachDescendant { if $0.kind == .text { label = $0 } } }
        return screen.type.placed(try XCTUnwrap(label))
    }

    func testPrint() throws {
        for (index, (before, after, style)) in [("ff", "Hi", ""), ("AW", "Hi", ""), ("AW", "👋🎉", ""), ("Ay", "👋🎉", ""), ("W👋", "🎉go", ""), ("ff", "Hi", ".italic()"), ("oO", "Hi", "")].enumerated() {
            for kern in ["", ".kerning(-12)"] {
                let first = "Span(\"\(before)\")\(kern)\(style)", next = "Span(\"\(after)\")\(kern).color(.green)"
                let marked = "Text { \(first); \(next).background(.red, padding: 0) }", name = "\(index)\(kern.isEmpty ? "plain" : "kern")"
                _ = try shot(marked, name + "-marked")
                let whole = try placed(marked), alone = try placed("Text { \(first) }")
                guard let figure = whole.backgrounds.first, case let .rounded(rect, radius) = figure.figure else { print("DEBUG", name, "no figure"); continue }
                let count = before.utf8.count
                print("DEBUG", name, before, after, "rect", rect, "whole width", whole.block.widths, "alone width", alone.block.widths, "size", alone.block.size, "x of next", whole.block.x(0, count), "x of last letter", whole.block.x(0, count - (before.last?.utf8.count ?? 1)))
                let box = "Rectangle().fill(.red).cornerRadius(\(Double(radius))).frame(width: \(Double(rect.width)), height: \(Double(rect.height))).offset(x: \(Double(rect.minX)), y: \(Double(rect.minY)))"
                let below = try shot(box + "\nText { \(first) }", name + "-below"), above = try shot("Text { \(first) }\n" + box, name + "-above")
                print("DEBUG", name, "order matters", below != above)
            }
        }
    }
}
