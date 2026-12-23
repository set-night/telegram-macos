// swift-tools-version:5.9
import Foundation
import PackageDescription

let services = Target.Dependency.product(name: "PlatformServices", package: "PlatformServices")
let colors = Target.Dependency.product(name: "Colors", package: "Strings")
let package = Package(
    name: "PortabilityProbe",
    platforms: [.macOS(.v12)],
    dependencies: [
        .package(path: "PlatformServices"),
        .package(path: "Strings"),
        .package(path: "ColorPalette"),
        .package(path: "LoomStore"),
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
        .testTarget(name: "LockdownModeTests", dependencies: ["LockdownMode", services], path: "LockdownMode/Tests/LockdownModeTests"),
        .target(name: "LockdownDialogs", path: "LockdownMode/Sources/LockdownDialogs",
                sources: ["ConfirmationParticles.swift"]),
        .testTarget(name: "LockdownDialogsTests", dependencies: ["LockdownDialogs"],
                    path: "LockdownMode/Tests/LockdownDialogsTests", sources: ["ConfirmationParticlesTests.swift"]),
        .target(name: "StoriesUI", dependencies: [services], path: "StoriesUI/Sources/StoriesUI",
                sources: ["StoryCreationCoordinates.swift"]),
        .testTarget(name: "StoriesUITests", dependencies: ["StoriesUI"],
                    path: "StoriesUI/Tests/StoriesUITests", sources: ["StoryCreationCoordinatesTests.swift"]),
        .target(name: "HTMLBubblePolicy", path: "HTMLBubbles/Sources/HTMLBubblePolicy"),
        .testTarget(name: "HTMLBubblePolicyTests", dependencies: ["HTMLBubblePolicy"], path: "HTMLBubbles/Tests/HTMLBubblePolicyTests"),
        .target(name: "LiveCaptionsContract", path: "LiveCaptions/Sources/LiveCaptionsContract"),
        .target(name: "LiveCaptionsStreams", dependencies: ["LiveCaptionsContract"], path: "LiveCaptions/Sources/LiveCaptionsStreams"),
        .testTarget(name: "LiveCaptionsStreamsTests", dependencies: ["LiveCaptionsContract", "LiveCaptionsStreams"],
                    path: "LiveCaptions/Tests/LiveCaptionsStreamsTests"),
        .target(name: "LiveCaptions", dependencies: ["LiveCaptionsContract"], path: "LiveCaptions/Sources/LiveCaptions"),
        .testTarget(name: "LiveCaptionsCoreTests", dependencies: ["LiveCaptions"], path: "LiveCaptions/Tests/LiveCaptionsCoreTests",
                    sources: ["CaptionResamplerReferenceTests.swift", "CallCaptionsEngineTests.swift"]),
    ]
)

#if os(macOS)
let mac = Target.Dependency.product(name: "PlatformMac", package: "PlatformMac")
let core = Target.Dependency.product(name: "LoomCore", package: "Loom")
let ui = Target.Dependency.product(name: "LoomUI", package: "Loom")
package.dependencies += [
    .package(path: "PlatformMac"), .package(path: "Loom"),
    .package(path: "LoomTelegram"), .package(path: "ImageDecodeXPC"),
]
let stories = package.targets.first { $0.name == "StoriesUI" }!
stories.dependencies.append(.product(name: "ImageDecodeXPC", package: "ImageDecodeXPC"))
stories.sources = ["StoryCreationCoordinates.swift", "StoryCreationSourceLocation.swift"]
package.targets.first { $0.name == "LockdownModeTests" }!.dependencies.append(mac)
let dialogs = package.targets.first { $0.name == "LockdownDialogs" }!
dialogs.dependencies = [services, colors, core, ui, "TelegramTheme"]
dialogs.sources = ["ConfirmationParticles.swift", "LockdownDialogsHooks.swift", "LockdownParticleField.swift"]
package.targets += [
    .target(name: "TelegramTheme", dependencies: [core, ui], path: "TelegramTheme/Sources/TelegramTheme",
            sources: ["LoomArtwork.swift"]),
    .target(name: "LoomAppKit", dependencies: [mac, services, core, ui], path: "LoomAppKit/Sources/LoomAppKit",
            sources: ["LoomMetalTrack.swift", "LayerActions.swift", "WindowAttachment.swift"]),
    .target(name: "InputDataUI", dependencies: [core, ui], path: "InputDataUI/Sources/InputDataUI",
            sources: ["LoomChainedImageSource.swift"]),
    .testTarget(name: "NativeProbeTests", dependencies: [
        "LockdownDialogs", "LoomAppKit", "InputDataUI", "SettingsState", mac, core, ui,
        .product(name: "LoomTools", package: "Loom"), .product(name: "LoomTelegram", package: "LoomTelegram"),
    ], path: "PortabilityProbe/Tests"),
]
#else
package.targets.first { $0.name == "LiveCaptions" }!.exclude = ["LiveCaptionsClient.swift", "LiveCaptionsXPCProtocols.swift"]
#endif

for target in package.targets {
    guard let path = target.path, let sources = target.sources else { continue }
    let files = try FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory + "/" + path)
    target.exclude = files.filter { !sources.contains($0) }.sorted()
}
