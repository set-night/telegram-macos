from pathlib import Path
import sys

root = Path(sys.argv[1])
tests = root / "Tests/PlatformMacTests/MacMediaControlsTests.swift"
source = tests.read_text()
provider_test = """
    func testTheMacPlatformProvidesTheControls() {
        XCTAssertTrue(MacPlatform().mediaControls is MacMediaControls)
    }
"""
if source.count(provider_test) != 1:
    raise SystemExit("Platform provider test changed")
tests.write_text(source.replace(provider_test, ""))

image = root / "Sources/PlatformMac/MacImage.swift"
source = image.read_text()
storage = source[source.index("private final class MacImage:"):source.index("public extension MacPlatform {")]
conversion = source[source.index("public extension PlatformImage {"):source.index("extension NSImage: @retroactive")]
image.write_text("import AppKit\nimport PlatformColorMac\nimport PlatformRasterMac\nimport PlatformServices\n\n" + storage + conversion)

(root / "Package.swift").write_text("""// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "PlatformMac",
    platforms: [.macOS(.v10_13)],
    dependencies: [.package(name: "PlatformServices", path: "../PlatformServices"),
                   .package(name: "BoundedInflate", path: "../BoundedInflate")],
    targets: [
        .target(name: "PlatformColorMac",
                dependencies: [.product(name: "PlatformServices", package: "PlatformServices")]),
        .target(name: "PlatformRasterMac",
                dependencies: [.product(name: "BoundedMemory", package: "BoundedInflate")]),
        .target(name: "PlatformMac",
                dependencies: ["PlatformColorMac", "PlatformRasterMac",
                               .product(name: "PlatformServices", package: "PlatformServices")]),
        .testTarget(name: "PlatformMacTests", dependencies: ["PlatformMac",
                .product(name: "PlatformServices", package: "PlatformServices")])
    ]
)
""")
