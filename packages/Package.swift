// swift-tools-version:5.9
import Foundation
import PackageDescription

let services = Target.Dependency.product(name: "PlatformServices", package: "PlatformServices")
let colors = Target.Dependency.product(name: "Colors", package: "Strings")
let core = Target.Dependency.product(name: "LoomCore", package: "Loom")
let profile = Target.Dependency.product(name: "LoomTelegram", package: "LoomTelegram")
let serviceManifest = try String(contentsOfFile: Context.packageDirectory + "/PlatformServices/Package.swift", encoding: .utf8)
let package = Package(
    name: "PortabilityProbe",
    platforms: [.macOS(serviceManifest.contains(".macOS(.v12)") ? .v12 : .v10_13)],
    dependencies: [
        .package(path: "PlatformServices"), .package(path: "Strings"), .package(path: "ColorPalette"),
        .package(path: "Loom"), .package(path: "LoomTelegram"), .package(path: "LoomStore"),
    ],
    targets: [
        .target(name: "SettingsState", path: "SettingsUI/Sources/SettingsState"),
        .testTarget(name: "SettingsStateTests", dependencies: ["SettingsState"], path: "SettingsUI/Tests/SettingsStateTests"),
        .target(name: "SettingsUI", dependencies: [
            "SettingsState", services, colors, "ColorPalette", .product(name: "Strings", package: "Strings"),
            .product(name: "LoomDeveloperClient", package: "LoomStore"),
        ], path: "SettingsUI/Sources/SettingsUI",
           sources: ["SearchRouting", "SettingsAgentThemeDesign.swift", "LoomDeveloperMCPLaunch.swift"]),
        .testTarget(name: "SettingsUIAccountResetTests", dependencies: ["SettingsUI"],
                    path: "SettingsUI/Tests/SettingsUIAccountResetTests", sources: ["SearchRouting", "ClaudeDesktopConfigTests.swift"]),
        .target(name: "LockdownMode", dependencies: [services], path: "LockdownMode/Sources/LockdownMode"),
    ]
)

var lockdown: [Target.Dependency] = ["LockdownMode", services]
var dialogs: [Target.Dependency] = [services, core]
var files = ["ConfirmationParticles.swift", "LockdownDialogsHooks.swift"]
var tests: [Target.Dependency] = ["LockdownMode", "LockdownDialogs", "SettingsState", "InputDataUI", core, profile,
                                 .product(name: "LoomCompiler", package: "Loom")]

#if os(macOS)
let mac = Target.Dependency.product(name: "PlatformMac", package: "PlatformMac")
let ui = Target.Dependency.product(name: "LoomUI", package: "Loom")
package.dependencies.append(.package(path: "PlatformMac"))
package.targets += [
    .target(name: "TelegramTheme", dependencies: [core, ui], path: "TelegramTheme/Sources/TelegramTheme", sources: ["LoomArtwork.swift"]),
    .target(name: "LoomAppKit", dependencies: [mac, services, core, ui], path: "LoomAppKit/Sources/LoomAppKit",
            sources: ["LayerActions.swift", "WindowAttachment.swift"]),
    .testTarget(name: "LockdownDialogsTests", dependencies: ["LockdownDialogs", colors],
                path: "LockdownMode/Tests/LockdownDialogsTests", sources: ["ConfirmationParticleRenderingTests.swift"]),
]
files.append("LockdownParticleField.swift")
dialogs += [colors, ui, "TelegramTheme"]
lockdown.append(mac)
tests += [mac, "LoomAppKit", .product(name: "LoomTools", package: "Loom")]
#else
let ui = Target.Dependency.target(name: "LoomUI")
package.targets.append(.target(name: "LoomUI", dependencies: [core], path: "Loom/Sources/LoomUI/Portable",
                               sources: ["ImageSource.swift"], swiftSettings: [.define("LOOM_PORTABLE")]))
#endif

package.targets += [
    .target(name: "InputDataUI", dependencies: [core, ui], path: "InputDataUI/Sources/InputDataUI", sources: ["LoomChainedImageSource.swift"]),
    .target(name: "LockdownDialogs", dependencies: dialogs, path: "LockdownMode/Sources/LockdownDialogs", sources: files),
    .testTarget(name: "LockdownModeTests", dependencies: lockdown, path: "LockdownMode/Tests/LockdownModeTests"),
    .testTarget(name: "PortabilityProbeTests", dependencies: tests + [ui], path: "PortabilityProbe/Tests"),
]

for target in package.targets {
    guard let path = target.path, let sources = target.sources else { continue }
    let entries = try FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory + "/" + path)
    target.exclude = entries.filter { !sources.contains($0) }.sorted()
}
