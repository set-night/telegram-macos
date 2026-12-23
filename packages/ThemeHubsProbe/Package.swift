// swift-tools-version:5.9
import PackageDescription
let common: [Target.Dependency] = ["FoundationUtils", "Svg", .product(name: "LoomCoreShared", package: "Loom"), .product(name: "LoomUI", package: "Loom"), .product(name: "PlatformServices", package: "PlatformServices"), .product(name: "Colors", package: "Strings"), .product(name: "Strings", package: "Strings"), .product(name: "ColorPalette", package: "ColorPalette"), .product(name: "TelegramIconsTheme", package: "TelegramIconsTheme"), .product(name: "PlatformMac", package: "PlatformMac")]
let package = Package(name: "ThemeHubsProbe", platforms: [.macOS(.v10_13)], dependencies: ["Loom", "PlatformServices", "Strings", "Svg", "ColorPalette", "TelegramIconsTheme", "PlatformMac"].map { .package(name: $0, path: "../" + $0) }, targets: [
 .target(name: "FoundationUtils"),
 .target(name: "NewTheme", dependencies: common),
 .target(name: "OldTheme", dependencies: common),
 .testTarget(name: "ProbeTests", dependencies: ["NewTheme", "OldTheme"] + common),
])
