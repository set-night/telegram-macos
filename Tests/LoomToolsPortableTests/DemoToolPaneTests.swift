@testable import LoomTools
import XCTest

final class DemoToolPaneTests: XCTestCase {
    private class Control {
        let title: String
        init(_ title: String) { self.title = title }
    }

    private final class Button: Control {
        let checked: Bool?
        init(_ title: String, checked: Bool?) {
            self.checked = checked
            super.init(title)
        }
    }

    private final class Menu: Control, DemoToolMenu {
        let titles: [String]
        var indexOfSelectedItem: Int
        var titleOfSelectedItem: String? { titles.indices.contains(indexOfSelectedItem) ? titles[indexOfSelectedItem] : nil }
        init(_ titles: [String], selected: Int, description: String) {
            self.titles = titles
            indexOfSelectedItem = selected
            super.init(description)
        }
    }

    private final class Field: Control, DemoToolField {
        var stringValue: String
        init(_ hint: String, value: String) {
            stringValue = value
            super.init(hint)
        }
    }

    private final class Panel: DemoToolPanel {
        var handlers: [ObjectIdentifier: () -> Void] = [:]
        var help = ""
        var shownText = ""
        var controls: [Control] = []
        var drawn: [String] = []

        func show(help: String) { self.help = help }
        func show(text: String) {
            shownText = text
            drawn.append(text)
        }
        func removeControls() { controls.removeAll() }
        func placeButton(_ title: String, checked: Bool?) -> AnyObject { place(Button(title, checked: checked)) }
        func placeMenu(_ titles: [String], selected: Int, description: String) -> DemoToolMenu { place(Menu(titles, selected: selected, description: description)) }
        func placeField(_ hint: String, value: String) -> DemoToolField { place(Field(hint, value: value)) }

        private func place<T: Control>(_ control: T) -> T {
            controls.append(control)
            return control
        }
    }

    func testControlsKeepTheirOrderAndStartValues() throws {
        let panel = Panel()
        panel.addMenu(["1×", "2×"], selected: 1, description: "Raster scale")
        panel.addMenu(["English"], description: "Locale")
        panel.addButton("RTL", checked: true) {}
        panel.addButton("Run") {}
        _ = panel.addField("Key")
        let arguments = panel.addField("JSON arguments", value: "{}")
        XCTAssertEqual(panel.controls.map(\.title), ["Raster scale", "Locale", "RTL", "Run", "Key", "JSON arguments"])
        XCTAssertEqual(panel.controls.compactMap { ($0 as? Menu)?.titleOfSelectedItem }, ["2×", "English"])
        XCTAssertEqual(panel.controls.compactMap { $0 as? Button }.map(\.checked), [true, nil])
        XCTAssertEqual(panel.controls.compactMap { ($0 as? Field)?.stringValue }, ["", "{}"])
        arguments.stringValue = "[]"
        XCTAssertEqual((panel.controls.last as? Field)?.stringValue, "[]")
    }

    func testAControlRunsOnlyItsOwnAction() {
        let panel = Panel()
        var calls: [String] = []
        let scale = panel.addMenu(["1×", "2×", "3×"], description: "Scale") { calls.append("scale \($0)") }
        let silent = panel.addMenu(["a"], description: "Silent"), field = panel.addField("Key")
        panel.addButton("Run") { calls.append("run") }
        (scale as? Menu)?.indexOfSelectedItem = 2
        panel.press(scale)
        panel.press(silent)
        panel.press(field)
        panel.press(panel.controls[3])
        XCTAssertEqual(calls, ["scale 2", "run"])
    }

    func testAnotherToolStartsEmpty() {
        let panel = Panel()
        var calls: [String] = []
        panel.prepare(help: "Capture a preview")
        panel.addButton("Capture") { calls.append("capture") }
        panel.text = "No snapshot captured"
        let old = panel.controls[0]
        panel.prepare(help: "Record interactions")
        XCTAssertEqual(panel.help, "Record interactions")
        XCTAssertEqual(panel.text, "")
        XCTAssertTrue(panel.controls.isEmpty)
        panel.addButton("Record") { calls.append("record") }
        panel.press(old)
        XCTAssertEqual(calls, [])
        panel.press(panel.controls[0])
        XCTAssertEqual(calls, ["record"])
    }

    func testAnActionCanReplaceTheTool() {
        let panel = Panel()
        panel.addButton("Next") { [unowned panel] in
            panel.prepare(help: "Next tool")
            panel.addButton("Back") {}
        }
        panel.press(panel.controls[0])
        XCTAssertEqual(panel.controls.map(\.title), ["Back"])
        XCTAssertEqual(panel.handlers.count, 1)
    }

    func testAMenuDoesNotKeepItselfAlive() {
        let panel = Panel()
        weak var menu: Menu?
        menu = panel.addMenu(["a"], description: "Locale") { _ in } as? Menu
        XCTAssertNotNil(menu)
        panel.removeControls()
        XCTAssertNil(menu)
    }

    func testOnlyNewTextIsDrawn() {
        let panel = Panel()
        panel.text = ""
        panel.text = "Replay finished"
        panel.text = "Replay finished"
        panel.text += "\n1. tap"
        XCTAssertEqual(panel.text, "Replay finished\n1. tap")
        panel.prepare(help: "")
        panel.prepare(help: "")
        XCTAssertEqual(panel.drawn, ["Replay finished", "Replay finished\n1. tap", ""])
    }
}
