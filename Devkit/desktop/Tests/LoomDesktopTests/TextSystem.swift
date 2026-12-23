@testable import LoomDesktop
import LoomCompiler
import XCTest

enum TextSystem {
    private static var isReady = false

    static func start() throws {
        guard !isReady else { return }
        let screen = try Screen(document: LoomCompiler.compile("Rect()"), title: "", size: CGSize(width: 16, height: 16), state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        isReady = try Desktop.run(screen, Options(["empty.loom", "--shot", file.path]))
        XCTAssertTrue(isReady)
    }
}
