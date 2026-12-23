// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "every-probe",
    dependencies: [
        .package(name: "Loom", path: "../../app/packages/Loom"),
        .package(name: "LoomTelegram", path: "../../app/packages/LoomTelegram"),
    ],
    targets: [
        .target(name: "CProbe"),
        .executableTarget(
            name: "probe",
            dependencies: [
                "CProbe",
                .product(name: "LoomCore", package: "Loom"),
                .product(name: "LoomCompiler", package: "Loom"),
                .product(name: "LoomTelegram", package: "LoomTelegram"),
            ],
            swiftSettings: [.unsafeFlags(["-package-name", "loom"])]),
    ]
)
