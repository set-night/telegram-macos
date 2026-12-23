@testable import LoomDesktop
import XCTest

final class BlurTests: XCTestCase {
    private func shot(_ modifiers: String) throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sample = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../media/fixtures/sample.jpg").standardizedFileURL
        try FileManager.default.copyItem(at: sample, to: folder.appendingPathComponent("cover.jpg"))
        try Data(#"{"cover": "cover.jpg"}"#.utf8).write(to: folder.appendingPathComponent("media.json"))
        let source = "ZStack { Image(\"cover\").contentMode(.fill).frame(width: 60, height: 60)\(modifiers) }.fillWidth().fillHeight()"
        try Data(source.utf8).write(to: folder.appendingPathComponent("cover.loom"))
        let picture = folder.appendingPathComponent("out.png")
        let options = try Options([folder.appendingPathComponent("cover.loom").path, "--media", folder.appendingPathComponent("media.json").path, "--size", "160x160", "--shot", picture.path])
        XCTAssertTrue(try Desktop.run(Screen(options), options))
        return try Data(contentsOf: picture)
    }

    func testABlurredPictureIsSoft() throws {
        let sharp = try shot(""), soft = try shot(".blur(8)")
        XCTAssertNotEqual(sharp, try shot(".hidden(true)"))
        XCTAssertNotEqual(sharp, soft)
        XCTAssertNotEqual(soft, try shot(".blur(3)"))
        XCTAssertNotEqual(soft, try shot(".blur(8).opacity(0.3)"))
        XCTAssertEqual(try shot(".blur(0)"), sharp)
        XCTAssertEqual(try shot(".blur(8)"), soft)
    }
}
