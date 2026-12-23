@testable import LoomDesktop
import LoomCompiler
import XCTest

final class GlassClipTests: XCTestCase {
    private static let page = CGSize(width: 120, height: 100)

    override func setUp() { GlassSetting.requested = .gpui }

    override func tearDown() { GlassSetting.requested = nil }

    private func shot(_ views: String...) throws -> Data {
        let stripes = "HStack(spacing: 0) { for i in range(12) { Rect().fill(i % 2 == 0 ? \"#ff3b30\" : \"#ffcc00\").frame(width: 10, height: 100) } }.frame(width: 120, height: 100)"
        let source = "state tab = 0\nZStack(alignment: .topLeading) {\n" + ([stripes] + views).joined(separator: "\n") + "\n}.frame(width: 120, height: 100)"
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: Self.page, state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["glass.loom", "--scale", "2", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func curtain(_ holes: [CGRect]) -> String {
        let xs = Set(holes.flatMap { [$0.minX, $0.maxX] } + [0, Self.page.width]).sorted()
        let ys = Set(holes.flatMap { [$0.minY, $0.maxY] } + [0, Self.page.height]).sorted()
        return zip(ys, ys.dropFirst()).flatMap { top, bottom in
            zip(xs, xs.dropFirst()).compactMap { left, right in
                let cell = CGRect(x: left, y: top, width: right - left, height: bottom - top)
                guard !holes.contains(where: { $0.contains(CGPoint(x: cell.midX, y: cell.midY)) }) else { return nil }
                return "Rect().fill(\"#000000\").frame(width: \(cell.width), height: \(cell.height)).offset(x: \(left), y: \(top))"
            }
        }.joined(separator: "\n")
    }

    private func corners(_ r: CGRect, _ side: CGFloat) -> [CGRect] {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX - side, y: r.minY), CGPoint(x: r.minX, y: r.maxY - side), CGPoint(x: r.maxX - side, y: r.maxY - side)]
            .map { CGRect(origin: $0, size: CGSize(width: side, height: side)) }
    }

    private func card(_ content: String, _ modifiers: String = ".cornerRadius(24).clip()") -> String {
        "ZStack(alignment: .topLeading) {\nRect().fill(\"#0a84ff\").frame(width: 100, height: 80)\n\(content)\n}.frame(width: 100, height: 80)\(modifiers).offset(x: 10, y: 10)"
    }

    private func glass(_ width: Int, _ height: Int, x: Int = 0, y: Int = 0) -> String {
        "ZStack {}.frame(width: \(width), height: \(height)).glass(radius: 4).offset(x: \(x), y: \(y))"
    }

    private func assertKeepsCorners(_ view: String, without empty: String, _ holes: [CGRect], line: UInt = #line) throws {
        XCTAssertNotEqual(try shot(view), try shot(empty), "no glass", line: line)
        XCTAssertEqual(try shot(view, curtain(holes)), try shot(empty, curtain(holes)), "corners", line: line)
    }

    func testGlassEndsAtTheRoundedCornersOfItsParent() throws {
        let holes = corners(CGRect(x: 10, y: 10, width: 100, height: 80), 6)
        try assertKeepsCorners(card(glass(100, 80)), without: card(""), holes)
        for hole in corners(CGRect(x: 18, y: 18, width: 84, height: 64), 2) {
            XCTAssertNotEqual(try shot(card(glass(100, 80)), curtain([hole])), try shot(card(""), curtain([hole])), "\(hole)")
        }
        try assertKeepsCorners(card("ZStack(alignment: .topLeading) { \(glass(100, 40)) }.frame(width: 100, height: 40)"), without: card(""), Array(holes[0...1]))
    }

    func testNestedRoundedParentsCutGlassTogether() throws {
        func inner(_ content: String) -> String {
            card("ZStack(alignment: .topLeading) {\n\(content)\n}.frame(width: 70, height: 50).cornerRadius(20).clip().offset(x: 0, y: 30)")
        }
        try assertKeepsCorners(inner(glass(100, 50)), without: inner(""), [
            CGRect(x: 10, y: 40, width: 5, height: 5), CGRect(x: 75, y: 40, width: 5, height: 5), CGRect(x: 75, y: 85, width: 5, height: 5), CGRect(x: 10, y: 84, width: 6, height: 6)
        ])
    }

    func testAGroupIsCutByItsParentsAndByItsOwnCorners() throws {
        let holes = corners(CGRect(x: 10, y: 10, width: 100, height: 80), 6), members = glass(48, 80) + "\n" + glass(48, 80, x: 52)
        try assertKeepsCorners(card("ZStack(alignment: .topLeading) {\n\(members)\n}.frame(width: 100, height: 80).glassGroup(spacing: 8)"), without: card(""), holes)
        try assertKeepsCorners(card(members, ".glassGroup(spacing: 8).cornerRadius(24).clip()"), without: card(""), holes)
    }

    func testGlassSegmentsAreCutByTheirParent() throws {
        func bar(_ content: String) -> String { "ZStack {\n\(content)\n}.frame(width: 60, height: 24).cornerRadius(12).clip().offset(x: 30, y: 38)" }
        try assertKeepsCorners(bar("Segments(titles: [\"One\", \"Two\"], binding: $tab, glassSize: \"xl\").frame(width: 60, height: 24)"), without: bar(""),
                               corners(CGRect(x: 30, y: 38, width: 60, height: 24), 3))
    }

    func testGlassAwayFromTheCornersLooksAsInASquareParent() throws {
        let middle = curtain([CGRect(x: 40, y: 20, width: 40, height: 60)]), content = glass(30, 40, x: 35, y: 20)
        XCTAssertEqual(try shot(card(content), middle), try shot(card(content, ".clip()"), middle))
    }
}
