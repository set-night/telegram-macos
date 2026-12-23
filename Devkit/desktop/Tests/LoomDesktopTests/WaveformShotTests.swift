@testable import LoomDesktop
import LoomCompiler
import XCTest

final class WaveformShotTests: XCTestCase {
    private struct Bar {
        let x, y, width, height: Int
        let color: String
    }

    private struct Colors {
        let own: String, outside: String?, played: String?
    }

    private let size = CGSize(width: 240, height: 200)

    private func shot(_ views: [String]) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(views.joined(separator: "\n")) }.frame(width: 240, height: 200)"), title: "", size: size, state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["waveform.loom", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func rects(_ bars: [Bar], _ x: Int = 0, _ y: Int = 0) -> [String] {
        bars.map { "Rect().fill(\"\($0.color)\").frame(width: \($0.width), height: \($0.height)).offset(x: \(x + $0.x), y: \(y + $0.y))" }
    }

    private func waveform(_ peaks: [Double], _ colors: Colors, width: Int = 30, more: String = "", alignment: String = "center", at x: Int = 0, _ y: Int = 0) -> String {
        let extra = [("outside", colors.outside), ("played", colors.played)].compactMap { name, color in color.map { ", \(name): \"\($0)\"" } }.joined()
        return "Waveform(\(peaks), color: \"\(colors.own)\"\(extra), bars: [\"width\": 4, \"gap\": 2, \"min\": 2, \"max\": 16, \"radius\": 0, \"alignment\": \"\(alignment)\"]\(more)).frame(width: \(width), height: 20).offset(x: \(x), y: \(y))"
    }

    private let all = Colors(own: "#0000ff", outside: "#ff0000", played: "#00ff00")

    func testAPlayedRangeCutsABar() throws {
        XCTAssertEqual(try shot([waveform([1, 0.5, 1, 0, 1], all, more: ", from: 6, to: 18, progress: 8")]), try shot(rects([
            Bar(x: 0, y: 2, width: 4, height: 16, color: "#ff0000"), Bar(x: 6, y: 6, width: 2, height: 8, color: "#00ff00"), Bar(x: 8, y: 6, width: 2, height: 8, color: "#0000ff"),
            Bar(x: 12, y: 2, width: 4, height: 16, color: "#0000ff"), Bar(x: 18, y: 9, width: 4, height: 2, color: "#ff0000"), Bar(x: 24, y: 2, width: 4, height: 16, color: "#ff0000"),
        ])))
    }

    func testBarsStandAtTheBottomAndPlayWithoutARange() throws {
        XCTAssertEqual(try shot([waveform([1, 0.5, 1, 0, 1], all, more: ", progress: 10", alignment: "bottom")]), try shot(rects([
            Bar(x: 0, y: 4, width: 4, height: 16, color: "#00ff00"), Bar(x: 6, y: 12, width: 4, height: 8, color: "#00ff00"), Bar(x: 12, y: 4, width: 4, height: 16, color: "#0000ff"),
            Bar(x: 18, y: 18, width: 4, height: 2, color: "#0000ff"), Bar(x: 24, y: 4, width: 4, height: 16, color: "#0000ff"),
        ])))
    }

    func testEveryWidthSampleCountAndColorSet() throws {
        let palettes = [all, Colors(own: "#0000ff", outside: nil, played: nil), Colors(own: "#0000ff", outside: "#ff0000", played: nil), Colors(own: "#0000ff", outside: nil, played: "#00ff00")]
        for colors in palettes {
            var waveforms: [String] = [], expected: [String] = []
            for (row, samples) in [0, 1, 3, 9, 200].enumerated() {
                let peaks = (0..<samples).map { Double($0 % 9) / 8 }
                for (column, width) in [3, 4, 9, 10, 40, 58].enumerated() {
                    let x = column * 40 - (column == 5 ? 20 : 0), y = row * 40 + (column == 5 ? 20 : 0)
                    waveforms.append(waveform(peaks, colors, width: width, more: ", from: 6, to: 24, progress: 16", at: x, y))
                    var bars: [Bar] = []
                    for (i, peak) in peaks.enumerated() where i * 6 + 4 <= width {
                        let height = max(2, Int(peak * 16)), left = i * 6, inside = left + 2 >= 6 && left + 2 < 24
                        let color = !inside ? colors.outside ?? colors.own : left < 16 ? colors.played ?? colors.own : colors.own
                        bars.append(Bar(x: left, y: (20 - height) / 2, width: 4, height: height, color: color))
                    }
                    expected += rects(bars, x, y)
                }
            }
            XCTAssertEqual(try shot(waveforms), try shot(expected), "\(colors)")
        }
    }
}
