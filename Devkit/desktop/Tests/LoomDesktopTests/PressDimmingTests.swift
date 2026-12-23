@testable import LoomDesktop
import LoomCompiler
import XCTest

final class PressDimmingTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100), point = CGPoint(x: 100, y: 50)

    private func open(_ source: String) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:])
        screen.emitted = { _, _ in true }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func pressed(_ modifiers: String) throws -> Double {
        let screen = try open("ZStack { Image(\"face\").frame(width: 100, height: 40) }.fillWidth().fillHeight()\(modifiers).onTap {}")
        var alphas: [Double] = []
        screen.draw { _, canvas, _ in
            alphas.append(canvas.alpha)
            return true
        }
        screen.down(point, button: 0, clicks: 1, modifiers: 0)
        screen.frame(size, scale: 1, time: 1)
        return try XCTUnwrap(alphas.last)
    }

    func testAPressDimsAViewWithoutItsOwnFeedback() throws {
        XCTAssertEqual(try pressed(""), 0.6, accuracy: 0.001)
        XCTAssertEqual(try pressed(".pressOpacity(0.3)"), 0.3, accuracy: 0.001)
    }

    func testAViewWithAStateColorDoesNotDim() throws {
        for modifiers in [".hoverColor(.highlight)", ".pressColor(.highlight)", ".hoverColor(.highlight).pressOpacity(0.3)", ".pressColor(\"#00000000\")", ".pressOpacity(1)"] {
            XCTAssertEqual(try pressed(modifiers), 1, modifiers)
        }
    }

    func testInteractiveGlassDimsOnlyWhereItCannotSwell() throws {
        let supported = GlassSetting.supported
        GlassSetting.supported = { true }
        defer { (GlassSetting.requested, GlassSetting.supported) = (nil, supported) }
        for (backend, alpha) in [(GlassBackend.gpui, 1.0), (.flat, 0.6)] {
            GlassSetting.requested = backend
            XCTAssertEqual(try pressed(".glass(radius: 12, interactive: true)"), alpha, accuracy: 0.001)
        }
    }

    func testControlsAndFieldsDoNotDim() throws {
        for control in ["Toggle(value: true).onTap {}", "Slider(value: $level)", "StepSlider(value: 1, steps: [\"S\", \"M\", \"L\"])", "Segments(titles: [\"A\", \"B\"], binding: $step)", "TextField(\"Name\", text: $name)"] {
            let screen = try open("state level = 0.5\nstate step = 0\nstate name = \"\"\nZStack { \(control).frame(width: 160, height: 40) }.fillWidth().fillHeight()")
            let e = try XCTUnwrap(screen.hit(point, Screen.interactive)?.element, control)
            XCTAssertFalse(PressScales.dims(e), control)
        }
    }
}
