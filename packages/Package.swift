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
        .target(name: "CaptureRegions", path: "ChatHeaderPanels/Sources/CaptureRegions"),
        .target(name: "ChatHeaderPanels", dependencies: ["CaptureRegions", services], path: "ChatHeaderPanels/Sources/ChatHeaderPanels/CaptureExclusion", exclude: ["CaptureProtectedMask.swift"]),
        .testTarget(name: "ChatHeaderPanelsTests", dependencies: ["ChatHeaderPanels", services], path: "ChatHeaderPanels/Tests/ChatHeaderPanelsTests/CaptureExclusion"),
        .target(name: "LiveCaptions", path: "LiveCaptions/Sources/LiveCaptions", sources: ["CaptionResampler.swift"]),
        .testTarget(name: "CaptionTests", dependencies: ["LiveCaptions"], path: "LiveCaptions/Tests/LiveCaptionsCoreTests", sources: ["CaptionResamplerReferenceTests.swift"]),
        .target(name: "GalleryUI", path: "GalleryUI/Sources/GalleryUI/VideoCaptions", exclude: ["VideoCaptionTiming.swift", "VideoCaptionsAudioSource.swift", "VideoCaptionsController.swift"]),
        .testTarget(name: "GalleryUITests", dependencies: ["GalleryUI"], path: "GalleryUI/Tests/GalleryUITests/VideoCaptions"),
        .target(name: "HTMLBubblePolicy", path: "HTMLBubbles/Sources/HTMLBubblePolicy"),
        .testTarget(name: "HTMLBubblePolicyTests", dependencies: ["HTMLBubblePolicy"], path: "HTMLBubbles/Tests/HTMLBubblePolicyTests"),
        .target(name: "MediaDecodeValidation", path: "MediaDecodeXPC/Sources/MediaDecodeValidation", sources: ["MediaDecodeLimits.swift"]),
        .target(name: "MediaDecodeXPC", dependencies: ["MediaDecodeValidation"], path: "MediaDecodeXPC/Sources/MediaDecodeXPC", sources: ["MediaDecodeStandby.swift"]),
        .testTarget(name: "MediaDecodeXPCTests", dependencies: ["MediaDecodeXPC"], path: "MediaDecodeXPC/Tests/MediaDecodeXPCTests", sources: ["MediaDecodeStandbyTests.swift"]),
    ]
)

var tests: [Target.Dependency] = ["SettingsState", "InputDataUI", core, profile, .product(name: "LoomCompiler", package: "Loom")]

#if os(macOS)
let mac = Target.Dependency.product(name: "PlatformMac", package: "PlatformMac")
let ui = Target.Dependency.product(name: "LoomUI", package: "Loom")
package.dependencies.append(.package(path: "PlatformMac"))
tests += [mac, .product(name: "LoomTools", package: "Loom")]
#else
let ui = Target.Dependency.target(name: "LoomUI")
package.targets.append(.target(name: "LoomUI", dependencies: [core], path: "Loom/Sources/LoomUI/Portable",
                               sources: ["ImageSource.swift"], swiftSettings: [.define("LOOM_PORTABLE")]))
#endif

package.targets += [
    .target(name: "InputDataUI", dependencies: [core, ui], path: "InputDataUI/Sources/InputDataUI", sources: ["LoomChainedImageSource.swift"]),
    .testTarget(name: "PortabilityProbeTests", dependencies: tests + [ui], path: "PortabilityProbe/Tests"),
]

for target in package.targets {
    guard let path = target.path, let sources = target.sources else { continue }
    let entries = try FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory + "/" + path)
    target.exclude = entries.filter { !sources.contains($0) }.sorted()
}
