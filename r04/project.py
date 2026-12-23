import re
import sys
from pathlib import Path


root = Path(sys.argv[1])
packages = root / "packages"
documents = packages / "DocumentXPC"
has_phone = (root / "submodules/telegram-ios/submodules/libphonenumber/Package.swift").is_file()


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise SystemExit(f"Staging assumption changed: {old}")
    return source.replace(old, new)


def project(name, dependencies, products, targets):
    manifest = packages / name / "Package.swift"
    source = manifest.read_text()
    for dependency in dependencies:
        source = replace_once(source, f'        .package(name: "{dependency}", path: "../{dependency}"),\n', "")
    for kind, names in [("products", products), ("targets", targets)]:
        members = ", ".join(f'"{member}"' for member in names)
        source += f"\npackage.{kind}.removeAll {{ ![{members}].contains($0.name) }}\n"
    manifest.write_text(source)


project("PlatformMac", ["Loom", "PlatformIsolation", "UniqueGiftRenderer"],
        ["IsolatedBulk", "IsolatedXPC", "PlatformFormulaMac", "PlatformRasterMac"],
        ["IsolatedBulk", "IsolatedXPC", "ServiceSandbox", "PlatformFormulaMac", "PlatformRasterMac"])

text_detection = packages / "LoomTelegramAPI/Package.swift"
source = text_detection.read_text()
source = replace_once(source, '.target(name: "TextDetection", dependencies: [.product(name: "LoomCore", package: "Loom", condition: .when(platforms: [.linux, .windows]))])', '.target(name: "TextDetection")')
text_detection.write_text(source)
project("LoomTelegramAPI", ["Loom", "LoomTelegram"], ["TextDetection"], ["TextDetection"])

manifest = documents / "Package.swift"
source = manifest.read_text()
source = replace_once(source, '.product(name: "PlatformMac", package: "PlatformMac"), ', "")
if not has_phone:
    source = replace_once(source, '        .package(name: "libphonenumber", path: "../../submodules/telegram-ios/submodules/libphonenumber"),\n', "")
    if source.count('"libphonenumber", ') != 2:
        raise SystemExit("libphonenumber target dependencies changed")
    source = source.replace('"libphonenumber", ', "")
    parser = documents / "Sources/DocumentServer/DocumentNativeParsing.swift"
    native = replace_once(parser.read_text(), "import libphonenumber\n", "")
    native = replace_once(native, "    private static let phoneNumberUtility = NBPhoneNumberUtil()\n", "")
    native, replacements = re.subn(
        r'(?ms)^    static func formatPhone\(_ source: String\) -> DocumentPhone\? \{\n.*?^    }$',
        '    static func formatPhone(_ source: String) -> DocumentPhone? {\n'
        '        fatalError("Phone formatting is outside the R04 subject-only harness")\n'
        '    }',
        native,
    )
    if replacements != 1:
        raise SystemExit("DocumentNativeParser.formatPhone changed")
    parser.write_text(native)

source += """
package.targets.removeAll { $0.type == .test && $0.name != "DocumentXPCTests" }
package.targets.first { $0.name == "DocumentXPCTests" }!.sources = [
    "DocumentSubjectLiftingTests.swift", "DocumentTestSupport.swift", "R04SubjectVisionTests.swift"
]
"""
manifest.write_text(source)

for manifest in packages.glob("*/Package.swift"):
    with manifest.open("a") as file:
        file.write('\npackage.platforms = [.macOS("15.0")]\n')
