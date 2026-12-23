// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "StudioHarness", targets: [
    .target(name: "LoomUI", path: "LoomUI"),
    .target(name: "LoomPlugins", path: "LoomPlugins"),
    .target(name: "LoomTools", path: "LoomTools"),
    .target(name: "AssistantStudio", dependencies: ["LoomUI", "LoomPlugins", "LoomTools"], path: "Studio"),
    .testTarget(name: "SessionTests", dependencies: ["AssistantStudio"], path: "Tests"),
])
