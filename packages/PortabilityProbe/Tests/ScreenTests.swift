import Foundation
import LockdownMode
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
        ("InputDataUI", ["alerts.lockdown_confirm"]),
        ("SettingsUI", ["settings.root", "settings.lockdown", "settings.lockdown.intro", "settings.selectcolor",
                        "settings.selectcolor.parent", "settings.skins", "developer.workspace", "hiddenchats.revealcover",
                        "proxy.alert", "proxy.edit", "proxy.list"]),
    ]

    private func file(_ package: String, _ id: String) -> URL {
        root.appendingPathComponent("packages/\(package)/Sources/\(package)/Loom/\(id).loom")
    }

    func testKeyboardConfirmationAndCancellation() throws {
        let previous = LoomHostProfile.current
        LoomHostProfile.current = .telegram
        defer { LoomHostProfile.current = previous }
        let libraries = LoomTelegramLibraries.registry()
        let prelude = try LoomCompiler.PreparedPrelude(LoomPrelude.telegram)
        let compiled = try LoomScreenBuild.compile(file: file("InputDataUI", "alerts.lockdown_confirm"), prelude: prelude, libraries: libraries)
        let document = try Document(data: XCTUnwrap(compiled.binary), limits: .bundled)
        let press = try XCTUnwrap(document.meta["returnKey"]?.asString)
        XCTAssertEqual(press, "press")
        for approve in [false, true] {
            var responses: [Bool] = []
            let confirmation = LockdownConfirmation { responses.append($0) }
            let registry = LoomTelegramLibraries.registry()
            registry.implementAction("ui.done") { arguments, _ in confirmation.finish(arguments.first == .bool(true)) }
            let screen = LoomRuntime(document: document, initialState: ["hasWarning": .bool(false)], libraries: registry, trust: .app)
            func event(_ name: String, _ args: [Value] = []) {
                XCTAssertTrue(screen.handle(name, args, directInput: true), name)
                XCTAssertNil(screen.lastActionError, name)
                _ = screen.flush()
            }
            let right: [Value] = [.string("right"), .list([]), .bool(false)]
            event("key", [.string("right"), .list([]), .bool(true)])
            XCTAssertEqual(screen.value(of: "target")?.asDouble, 0)
            for _ in 0..<3 { event("key", right) }
            event(press)
            XCTAssertEqual(screen.value(of: "target")?.asDouble, 0.75)
            XCTAssertEqual(screen.value(of: "committed"), .bool(false))
            XCTAssertTrue(responses.isEmpty)
            if approve {
                event("key", right)
                event(press)
                event(press)
                XCTAssertEqual(screen.value(of: "committed"), .bool(true))
                event("confirmed")
                XCTAssertEqual(screen.value(of: "destroying"), .bool(true))
                event("close")
                XCTAssertTrue(responses.isEmpty)
            } else {
                event("close")
                XCTAssertEqual(responses, [false])
            }
            event("dissolved")
            event("dissolved")
            event("close")
            XCTAssertEqual(screen.value(of: "finished"), .bool(true))
            XCTAssertEqual(responses, [approve])
        }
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
