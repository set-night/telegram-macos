import Foundation
import LoomCore
import LoomTelegram
import LoomTools
import XCTest

final class ScreenTests: XCTestCase {
    func testAffectedScreens() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let previous = LoomHostProfile.current
        LoomHostProfile.current = .telegram
        defer { LoomHostProfile.current = previous }
        let tools = LoomDeveloperTools(root: root, profile: .telegram)
        let screens = [
            ("InputDataUI", ["alerts.lockdown_confirm"]),
            ("SettingsUI", ["settings.root", "settings.lockdown", "settings.lockdown.intro", "settings.selectcolor",
                            "settings.selectcolor.parent", "settings.skins", "developer.workspace", "hiddenchats.revealcover",
                            "proxy.alert", "proxy.edit", "proxy.list"]),
            ("FeatureScreensUI", ["location.picker"]),
            ("NewsUI", ["news.settings", "news.settings.language"]),
        ]
        for (package, ids) in screens {
            for id in ids {
                let file = root.appendingPathComponent("packages/\(package)/Sources/\(package)/Loom/\(id).test.loom")
                let report = try tools.test(file)
                print("\(id): \(report.passed) passed, \(report.failed) failed")
                XCTAssertFalse(report.tests.isEmpty, id)
                for test in report.tests where !test.passed {
                    XCTFail("\(test.file):\(test.line) \(test.name) — \(test.error ?? "failed")")
                }
            }
        }
    }
}
