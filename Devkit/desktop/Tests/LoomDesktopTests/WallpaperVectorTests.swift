@testable import LoomDesktop
import XCTest

final class WallpaperVectorTests: XCTestCase {
    private static let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"50\" height=\"50\"><path d=\"M0 45H25V50H0Z\"/></svg>"
    private static let png = "iVBORw0KGgoAAAANSUhEUgAAACgAAAPoCAYAAACs/rxEAAAA8UlEQVR42u3OsQkAAAzDsPz/dPtAxi4FCbw7AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADggznOoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0aNGjQoEGDBg0abBZun8iaLbV9UwAAAABJRU5ErkJggg=="
    private static let stars = ", pattern: \"stars\", patternSize: [20, 500]"

    private func shot(_ file: String, _ options: String, _ modifiers: String = "", over top: String = "", theme: String = "Day", colors: String = "\"#6080a0\", \"#e0a040\"") throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(Self.svg.utf8).write(to: folder.appendingPathComponent("stars.svg"))
        try XCTUnwrap(Data(base64Encoded: Self.png)).write(to: folder.appendingPathComponent("stars.png"))
        try Data("{\"stars\": \"stars.png\"}".utf8).write(to: folder.appendingPathComponent("media.json"))
        let wall = "Rect().gradient(colors: [\(colors)], type: \"wallpaper\"\(options)).frame(width: 120, height: 100)\(modifiers)"
        let page = folder.appendingPathComponent("wall.loom"), picture = folder.appendingPathComponent("out.png")
        try Data("ZStack { ZStack { \(wall)\n\(top) }.frame(width: 120, height: 100) }.fillWidth().fillHeight()".utf8).write(to: page)
        let art = file == "svg" ? ["--icons", folder.path] : ["--media", folder.appendingPathComponent("media.json").path]
        let options = try Options([page.path, "--size", "160x120", "--theme", theme, "--shot", picture.path] + art)
        XCTAssertTrue(try Desktop.run(Screen(options), options))
        return try Data(contentsOf: picture)
    }

    private func bars(_ color: String, _ blend: String = "") -> String {
        let bar = "Rect().fill(\"\(color)\").frame(width: 10, height: 50)\(blend)\nText(\"\").frame(width: 10, height: 50)"
        return "VStack(spacing: 0) { Text(\"\").frame(width: 120, height: 50)\nHStack(spacing: 0) { \(Array(repeating: bar, count: 6).joined(separator: "\n")) } }"
    }

    func testAVectorAndARasterPatternAreMixedLikeAColor() throws {
        for (intensity, color) in [(100, "#000000"), (-40, "#00000066")] {
            let expected = try shot("svg", "", over: bars(color, ".blend(\"softLightBlendMode\")"))
            for file in ["svg", "png"] {
                XCTAssertEqual(try shot(file, Self.stars + ", intensity: \(intensity)"), expected, "\(file) \(intensity)")
            }
            XCTAssertNotEqual(expected, try shot("svg", "", over: bars(color)))
        }
    }

    func testInADarkThemeBothPatternsAreDrawnOverTheColors() throws {
        let expected = try shot("svg", "", over: bars("#000000"), theme: "Night")
        let mixed = try shot("svg", "", over: bars("#000000", ".blend(\"softLightBlendMode\")"), theme: "Night")
        XCTAssertNotEqual(mixed, expected)
        for file in ["svg", "png"] {
            for options in ["", ", intensity: 30", ", invert: true"] { XCTAssertEqual(try shot(file, Self.stars + options, theme: "Night"), expected, file + options) }
            XCTAssertEqual(try shot(file, Self.stars + ", invert: false, intensity: 100", theme: "Night"), mixed, file)
        }
    }

    func testAVectorPatternFollowsItsOptionsLikeARasterOne() throws {
        let swirl = "\"#7FA381\", \"#FFF5C5\", \"#336F55\", \"#FBE37D\"", plain = try shot("svg", "", colors: swirl)
        XCTAssertEqual(try shot("svg", Self.stars + ", intensity: 0", colors: swirl), plain)
        var seen: Set<Data> = [plain]
        for (options, modifiers) in [("", ""), (", intensity: 90", ""), (", invert: true", ""), (", canvas: [110, 90]", ""), ("", ".cornerRadius(30)"), ("", ".opacity(0.5)")] {
            let vector = try shot("svg", Self.stars + options, modifiers, colors: swirl)
            XCTAssertEqual(vector, try shot("png", Self.stars + options, modifiers, colors: swirl), options + modifiers)
            XCTAssertTrue(seen.insert(vector).inserted, options + modifiers)
        }
    }

    func testATileIsDrawnAgainOnlyForMorePixels() {
        let motion = WallpaperMotion()
        func asked(_ name: String, _ width: Double, _ height: Double, _ scale: Double = 2) -> CGSize {
            motion.raster(name, Area(left: 3, top: 4, right: 3 + width, bottom: 4 + height), scale: scale)
        }
        XCTAssertEqual(asked("stars", 10.25, 5), CGSize(width: 10.5, height: 5))
        XCTAssertEqual(asked("stars", 8, 4), CGSize(width: 10.5, height: 5))
        XCTAssertEqual(asked("stars", 8, 6), CGSize(width: 8, height: 6))
        XCTAssertEqual(asked("moon", 2, 1), CGSize(width: 2, height: 1))
        XCTAssertEqual(asked("moon", 2, 1, 4), CGSize(width: 2, height: 1))
        XCTAssertEqual(asked("moon", 0, 0, 4), CGSize(width: 2, height: 1))
    }
}
