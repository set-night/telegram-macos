import Foundation
import LoomCompiler
import LoomCore
import LoomTelegram
import XCTest
#if os(macOS)
import LoomTools
#endif

final class ScreenTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    private let screens = [
        ("BusinessUI", ["business.location", "business.timezones"]),
        ("DataUsageUI", ["storage.usage"]),
        ("FeatureScreensUI", ["location.picker"]),
        ("NewsUI", ["news.settings", "news.settings.language"]),
        ("SettingsUI", ["settings.root", "settings.lockdown", "settings.lockdown.intro", "settings.selectcolor",
                        "settings.selectcolor.parent", "settings.skins", "developer.workspace", "hiddenchats.revealcover",
                        "proxy.alert", "proxy.edit", "proxy.list"]),
    ]

    private func file(_ package: String, _ id: String) -> URL {
        root.appendingPathComponent("packages/\(package)/Sources/\(package)/Loom/\(id).loom")
    }

    #if os(macOS)
    func testNativeScreenFixtures() throws {
        let previous = LoomHostProfile.current
        LoomHostProfile.current = .telegram
        defer { LoomHostProfile.current = previous }
        let tools = LoomDeveloperTools(root: root, profile: .telegram)
        for (package, ids) in screens {
            for id in ids {
                let report = try tools.test(file(package, id + ".test"))
                print("\(id): \(report.passed) passed, \(report.failed) failed")
                XCTAssertFalse(report.tests.isEmpty, id)
                for test in report.tests where !test.passed {
                    XCTFail("\(test.file):\(test.line) \(test.name) — \(test.error ?? "failed")")
                }
            }
        }
    }
    #else
    func testCompileScreensAndParseFixturesOnly() throws {
        let previous = LoomHostProfile.current
        LoomHostProfile.current = .telegram
        defer { LoomHostProfile.current = previous }
        let prelude = try LoomCompiler.PreparedPrelude(LoomPrelude.telegram)
        let libraries = LoomTelegramLibraries.registry()
        for (package, ids) in screens {
            for id in ids {
                let compiled = try LoomScreenBuild.compile(file: file(package, id), prelude: prelude, libraries: libraries)
                XCTAssertNotNil(compiled.binary, id)
                let text = try String(contentsOf: file(package, id + ".test"), encoding: .utf8)
                let cases = try LoomFixtureBlock.parse(text, keyword: "test")
                XCTAssertFalse(cases.isEmpty, id)
                print("\(id) compiled, \(cases.count) fixtures parsed")
            }
        }
    }
    #endif
}
