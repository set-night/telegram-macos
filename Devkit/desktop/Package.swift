// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Stand", products: [.executable(name: "LoomDesktop", targets: ["LoomDesktop"])], targets: [.executableTarget(name: "LoomDesktop"), .testTarget(name: "LoomDesktopTests")])
