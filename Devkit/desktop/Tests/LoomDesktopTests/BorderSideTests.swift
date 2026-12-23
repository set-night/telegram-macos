import Foundation
@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class BorderSideTests: XCTestCase {
    private func shot(_ content: String) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack { \(content) }.fillWidth().fillHeight()"), title: "", size: CGSize(width: 100, height: 100), state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["border.loom", "--scale", "1", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    func testATranslucentBorderPaintsEachCornerOnce() throws {
        let ink = "#ff000080"
        func bar(_ width: Int, _ height: Int, _ color: String) -> String { "Rect().fill(\"\(color)\").frame(width: \(width), height: \(height))" }
        let sides = try shot("Rect().fill(\"clear\").frame(width: 60, height: 40).border(\"\(ink)\", top: 6, bottom: 6, leading: 6, trailing: 6)")
        let bars = try shot("""
        VStack(spacing: 0) {
            \(bar(60, 6, ink))
            HStack(spacing: 0) { \(bar(6, 28, ink)); \(bar(48, 28, "clear")); \(bar(6, 28, ink)) }
            \(bar(60, 6, ink))
        }
        """)
        XCTAssertEqual(sides, bars)
        XCTAssertNotEqual(sides, try shot(bar(60, 40, "clear")))
    }
}
