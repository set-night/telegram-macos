// swift-tools-version:5.9
import PackageDescription

let loom: [Target.Dependency] = [.product(name: "LoomCore", package: "Loom"), .product(name: "LoomUI", package: "Loom")]
let base: [Target.Dependency] = ["SwiftSignalKit", "PlatformServices", .product(name: "PlatformMac", package: "PlatformMac"), .product(name: "Strings", package: "Strings"), .product(name: "Colors", package: "Strings")] + loom
let stubs = ["Postbox", "TelegramCore", "TelegramContext", "TelegramTheme", "TelegramMedia", "TelegramMediaImages", "TelegramUtils", "ChatModeTypes", "InputDataUI", "InstantPageRendering", "InAppSettings", "Localization", "LockdownDialogs"]
let model: [Target.Dependency] = ["Postbox", "TelegramCore", "TelegramContext"]
let screens = Target.PluginUsage.plugin(name: "LoomScreensPlugin", package: "LoomTelegram")

let pictures = Context.environment["PICTURES"] == "1"

let package = Package(
    name: "InstantPageHarness",
    platforms: [.macOS(.v10_13)],
    dependencies: [
        .package(name: "Loom", path: "../LoomCI"), .package(name: "LoomTelegram", path: "../LoomTelegram"), .package(name: "PlatformServices", path: "../PlatformServices"),
        .package(name: "PlatformMac", path: "../PlatformMac"), .package(name: "Strings", path: "../Strings"),
    ],
    targets: [
        .target(name: "SwiftSignalKit"), .target(name: "RangeSet"), .target(name: "Localization"), .target(name: "Postbox"),
        .target(name: "InAppSettings", dependencies: ["Postbox", "PlatformServices", "SwiftSignalKit", .product(name: "Strings", package: "Strings")]),
        .target(name: "TelegramCore", dependencies: ["Postbox", "SwiftSignalKit"]),
        .target(name: "FoundationUtils", dependencies: ["SwiftSignalKit"]),
        .target(name: "LockdownMode", dependencies: ["PlatformServices"]),
        .target(name: "LoomAppKit", dependencies: base + ["InAppSettings"], exclude: ["Loom"], plugins: [screens]),
        .target(name: "LockdownDialogs", dependencies: ["LockdownMode", "LoomAppKit"]),
        .target(name: "TelegramContext", dependencies: ["TelegramCore", "Postbox"]),
        .target(name: "TelegramTheme", dependencies: base + ["LoomAppKit"]),
        .target(name: "TelegramUtils", dependencies: base + model),
        .target(name: "ChatModeTypes"),
        .target(name: "TelegramMedia", dependencies: base + model + ["RangeSet"]),
        .target(name: "TelegramMediaImages", dependencies: base + model),
        .target(name: "InputDataUI", dependencies: base + ["FoundationUtils", "LoomAppKit", .product(name: "LoomTelegram", package: "LoomTelegram")]),
        .target(name: "InstantPageRendering", dependencies: base + model + ["InAppSettings", "TelegramTheme"]),
        .target(name: "InstantPageState"),
        .target(name: "InstantPageOld", dependencies: base + ["LockdownMode", "LockdownDialogs", "LoomAppKit", "TelegramUtils", "TelegramMedia", "RangeSet", "Localization"]),
        .target(name: "InstantPageUI", dependencies: base + stubs.map { .init(stringLiteral: $0) } + ["InstantPageState", "RangeSet", "FoundationUtils", "LoomAppKit", "LockdownMode", .product(name: "LoomTelegram", package: "LoomTelegram")], exclude: ["Loom"], plugins: [screens]),
        .testTarget(name: "InstantPageStateTests", dependencies: ["InstantPageState"]),
        .testTarget(name: "InstantPageUITests", dependencies: base + ["InstantPageUI", "InstantPageOld", "InputDataUI", "LoomAppKit", "LockdownMode", "LockdownDialogs", "TelegramMedia", "TelegramCore", "Postbox", "TelegramContext", "TelegramTheme", "InAppSettings", "InstantPageRendering", .product(name: "LoomTelegram", package: "LoomTelegram")]),
    ] + (pictures ? [
        .target(name: "InstantPageBase", dependencies: base + stubs.map { .init(stringLiteral: $0) } + ["RangeSet", "FoundationUtils", "LoomAppKit", "LockdownMode", .product(name: "LoomTelegram", package: "LoomTelegram")], exclude: ["Loom"], plugins: [screens]),
        .testTarget(name: "PictureTests", dependencies: base + ["InstantPageUI", "InstantPageBase"]),
    ] : [])
)
