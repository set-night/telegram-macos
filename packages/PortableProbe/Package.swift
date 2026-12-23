// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PortableProbe",
    platforms: [.macOS(.v10_13)],
    products: [.library(name: "PortableProbe", targets: ["PortableProbe"])],
    dependencies: [.package(name: "PlatformServices", path: "../PlatformServices")],
    targets: [
        .target(name: "PortableProbe", dependencies: [.product(name: "PlatformServices", package: "PlatformServices")]),
        .testTarget(name: "PortableProbeTests", dependencies: ["PortableProbe", .product(name: "PlatformServices", package: "PlatformServices")]),
    ]
)
