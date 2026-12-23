// swift-tools-version:5.9
import PackageDescription
let base: [Target.Dependency] = ["SwiftSignalKit", "PlatformServices", .product(name: "PlatformMac", package: "PlatformMac"), .product(name: "Strings", package: "Strings"), .product(name: "Colors", package: "Strings"), .product(name: "LoomCore", package: "Loom"), .product(name: "LoomUI", package: "Loom")]
let package = Package(name: "LockdownHarness", platforms: [.macOS(.v10_13)], dependencies: [
    .package(name: "Loom", path: "../LoomCI"), .package(name: "LoomTelegram", path: "../LoomTelegram"), .package(name: "PlatformServices", path: "../PlatformServices"),
    .package(name: "PlatformMac", path: "../PlatformMac"), .package(name: "Strings", path: "../Strings"),
], targets: [
    .target(name: "SwiftSignalKit"),
    .target(name: "InAppSettings", dependencies: ["PlatformServices", "SwiftSignalKit", .product(name: "Strings", package: "Strings")]),
    .target(name: "FoundationUtils", dependencies: ["SwiftSignalKit"]),
    .target(name: "LoomAppKit", dependencies: base + ["InAppSettings"], exclude: ["Loom"], plugins: [.plugin(name: "LoomScreensPlugin", package: "LoomTelegram")]),
    .target(name: "TelegramTheme", dependencies: base),
    .target(name: "InputDataUI", dependencies: base + ["LoomAppKit", "TelegramTheme"]),
    .target(name: "LockdownParticles"),
    .target(name: "LockdownDialogs", dependencies: base + ["LockdownParticles", "InputDataUI", "TelegramTheme", "FoundationUtils", "LoomAppKit"], resources: [.copy("Resources/LockdownWarning.tgs")]),
    .testTarget(name: "LockdownParticlesTests", dependencies: ["LockdownParticles"]),
    .testTarget(name: "LockdownDialogsTests", dependencies: base + ["LockdownDialogs", "InputDataUI", "LoomAppKit"]),
])
