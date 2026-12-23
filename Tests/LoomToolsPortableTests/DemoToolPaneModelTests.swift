@testable import LoomTools
import XCTest

final class DemoToolPaneModelTests: XCTestCase {
    func testControlsKeepTheirOrderAndStartValues() {
        let model = DemoToolPaneModel()
        model.prepare(help: "Pick a scale")
        let tags = [model.add(.menu(["1×", "2×"], selected: 1), "Raster scale"), model.add(.toggle(true), "RTL"), model.add(.field("{}"), "JSON"), model.add(.button, "Run")]
        XCTAssertEqual(model.help, "Pick a scale")
        XCTAssertEqual(model.controls.map(\.tag), tags)
        XCTAssertEqual(Set(tags).count, 4)
        XCTAssertEqual(model.controls.map(\.control), [
            DemoToolControl(kind: .menu(["1×", "2×"], selected: 1), title: "Raster scale"), DemoToolControl(kind: .toggle(true), title: "RTL"),
            DemoToolControl(kind: .field("{}"), title: "JSON"), DemoToolControl(kind: .button, title: "Run"),
        ])
    }

    func testAControlCallsOnlyItsOwnAction() {
        let model = DemoToolPaneModel()
        var calls: [String] = []
        let scale = model.add(.menu(["1×", "2×"], selected: 0), "Scale") { calls.append("scale \($0)") }
        let field = model.add(.field(""), "Key"), run = model.add(.button, "Run") { _ in calls.append("run") }
        model.send(scale, selected: 1)
        model.send(field)
        model.send(run)
        model.send(99)
        XCTAssertEqual(calls, ["scale 1", "run"])
    }

    func testAnOldControlDoesNothingAfterTheToolChanges() {
        let model = DemoToolPaneModel()
        var calls: [String] = []
        let old = model.add(.button, "Capture") { _ in calls.append("capture") }
        model.prepare(help: "Replay")
        XCTAssertTrue(model.controls.isEmpty)
        let new = model.add(.button, "Record") { _ in calls.append("record") }
        model.send(old)
        XCTAssertEqual(calls, [])
        model.send(new)
        XCTAssertEqual(calls, ["record"])
    }

    func testOnlyNewTextIsShown() {
        let model = DemoToolPaneModel()
        XCTAssertFalse(model.show(""))
        XCTAssertTrue(model.show("Replay finished"))
        XCTAssertFalse(model.show("Replay finished"))
        model.prepare(help: "")
        XCTAssertEqual(model.text, "Replay finished")
        XCTAssertTrue(model.show(""))
        XCTAssertEqual(model.text, "")
    }
}
