@testable import LoomDesktop
import LoomCompiler
import XCTest

final class ValueJumpTests: XCTestCase {
    private func shot(_ control: String, from value: Double, wait: String) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("""
        state at = \(value)
        VStack(spacing: 0) {
            Rect().frame(width: 200, height: 20).onTap { at = 0.8 }
            \(control).frame(width: 200, height: 20)
        }
        """), title: "", size: CGSize(width: 200, height: 40), state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["value.loom", "--wait", "1", "--click", "20,10", "--wait", wait, "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func check(_ control: String) throws {
        let animated = control + ".animation(duration: 1, curve: \"linear\")"
        let end = try shot(animated, from: 0.8, wait: "0.3")
        XCTAssertEqual(try shot(animated, from: 0.2, wait: "5"), end, "the value has not arrived")
        XCTAssertNotEqual(try shot(animated, from: 0.2, wait: "0.3"), end, "the value jumped to its end within 0.3 s of 1 s")
        XCTAssertEqual(try shot(control, from: 0.2, wait: "0.3"), end, "without .animation the value has to jump")
    }

    func testProgressMovesToItsNewValue() throws { try check("Progress(at)") }

    func testASliderMovesToItsNewValue() throws { try check("Slider(at, min: 0, max: 1)") }

    func testAKnobSliderMovesToItsNewValue() throws { try check("Slider(at, min: 0, max: 1, knob: 16, origin: 0.5)") }

    func testALinearBarMovesToItsNewValue() throws { try check("Slider(at, min: 0, max: 1, lineWidth: 4).linear([:])") }
}
