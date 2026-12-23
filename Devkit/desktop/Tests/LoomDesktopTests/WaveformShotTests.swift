@testable import LoomDesktop
import LoomCompiler
import XCTest

final class WaveformShotTests: XCTestCase {
    private func shot(_ body: String) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.frame(width: 40, height: 20)"), title: "", size: CGSize(width: 40, height: 20), state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["waveform.loom", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func bars(_ bars: [(x: Int, y: Int, width: Int, height: Int, color: String)]) -> String {
        bars.map { "Rect().fill(\"\($0.color)\").frame(width: \($0.width), height: \($0.height)).offset(x: \($0.x), y: \($0.y))" }.joined(separator: " ")
    }

    private func waveform(_ more: String, alignment: String = "center") -> String {
        "Waveform([1, 0.5, 1, 0, 1], color: \"#0000ff\", outside: \"#ff0000\", played: \"#00ff00\", bars: [\"width\": 4, \"gap\": 2, \"min\": 2, \"max\": 16, \"radius\": 0, \"alignment\": \"\(alignment)\"]\(more)).frame(width: 30, height: 20)"
    }

    func testBarsHaveTheirWidthGapHeightAndColour() throws {
        XCTAssertEqual(try shot(waveform(", from: 6, to: 18, progress: 8")), try shot(bars([
            (0, 2, 4, 16, "#ff0000"), (6, 6, 2, 8, "#00ff00"), (8, 6, 2, 8, "#0000ff"), (12, 2, 4, 16, "#0000ff"), (18, 9, 4, 2, "#ff0000"), (24, 2, 4, 16, "#ff0000")
        ])))
    }

    func testBarsStandAtTheBottomAndPlayWithoutARange() throws {
        XCTAssertEqual(try shot(waveform(", progress: 10", alignment: "bottom")), try shot(bars([
            (0, 4, 4, 16, "#00ff00"), (6, 12, 4, 8, "#00ff00"), (12, 4, 4, 16, "#0000ff"), (18, 18, 4, 2, "#0000ff"), (24, 4, 4, 16, "#0000ff")
        ])))
    }
}
