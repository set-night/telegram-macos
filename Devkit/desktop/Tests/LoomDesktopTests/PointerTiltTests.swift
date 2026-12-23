@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class PointerTiltTests: XCTestCase {
    func testThePictureMovesWithThePointer() throws {
        func shot(_ modifiers: String, _ steps: [String]) throws -> Data {
            let source = "ZStack { Rect().fill(\"#ff0000\").frame(width: 40, height: 40)\(modifiers) }.fillWidth().fillHeight().id(\"card\")"
            let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: CGSize(width: 100, height: 100), state: [:])
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: file) }
            XCTAssertTrue(try Desktop.run(screen, Options(["tilt.loom"] + steps + ["--shot", file.path])))
            return try Data(contentsOf: file)
        }
        let tilt = ".pointerTransform(reference: \"card\", parallaxX: 20, raw: true)", waits = Array(repeating: ["--wait", "0.1"], count: 30).flatMap { $0 }
        let rest = try shot("", [])
        XCTAssertEqual(try shot(tilt, []), rest)
        XCTAssertNotEqual(try shot(tilt, ["--hover", "99,50"] + waits), rest)
        XCTAssertEqual(try shot(tilt, ["--hover", "99,50"] + waits + ["--hover", "150,50"] + waits), rest)
    }
}
