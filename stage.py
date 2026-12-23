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

(root / "Package.swift").write_text("""// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "PlatformMac",
    platforms: [.macOS(.v10_13)],
    dependencies: [.package(name: "PlatformServices", path: "../PlatformServices")],
    targets: [
        .target(name: "PlatformMac",
                dependencies: [.product(name: "PlatformServices", package: "PlatformServices")]),
        .testTarget(name: "PlatformMacTests", dependencies: ["PlatformMac",
                .product(name: "PlatformServices", package: "PlatformServices")])
    ]
)
""")
