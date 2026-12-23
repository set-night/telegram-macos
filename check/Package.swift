// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Check", dependencies: [.package(name: "Loom", path: "../packages/Loom"), .package(name: "LoomTelegram", path: "../packages/LoomTelegram")], targets: [
    .executableTarget(name: "check", dependencies: [.product(name: "LoomCore", package: "Loom"), .product(name: "LoomCompiler", package: "Loom"), .product(name: "LoomTelegram", package: "LoomTelegram")]),
])
