// swift-tools-version:5.5

import PackageDescription

#if os(macOS)
let nativePackages: [Package.Dependency] = [
    .package(name: "PlatformMac", path: "../PlatformMac"),
    .package(name: "PlatformServices", path: "../PlatformServices"),
]
let native: [Target.Dependency] = [
    .product(name: "PlatformMac", package: "PlatformMac"),
    .product(name: "PlatformServices", package: "PlatformServices"),
]
#else
let nativePackages: [Package.Dependency] = []
let native: [Target.Dependency] = []
#endif

let package = Package(
    name: "UniqueGiftRenderer",
    platforms: [.macOS(.v10_13)],
    products: [
        .library(name: "UniqueGiftRenderer", targets: ["UniqueGiftRenderer"]),
    ],
    dependencies: nativePackages,
    targets: [
        .target(name: "UniqueGiftRenderer", dependencies: native),
        .testTarget(name: "UniqueGiftRendererTests", dependencies: ["UniqueGiftRenderer"]),
    ]
)

#if !os(macOS)
package.targets.first { $0.name == "UniqueGiftRenderer" }?.exclude = ["UniqueGiftBackgroundRenderer.swift"]
package.targets.first { $0.name == "UniqueGiftRendererTests" }?.exclude = [
    "CoreGraphicsBackground.swift", "UniqueGiftBackgroundRendererTests.swift", "UniqueGiftGlyphTests.swift",
]
#endif
