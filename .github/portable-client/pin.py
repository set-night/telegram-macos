import sys
from pathlib import Path

EDITS = {
    "Postbox/Sources/TimeBasedCleanup.swift": [
        ("    var flags: Int32 = 0\n    var fd: Int32 = 0\n", "    var flags: Int32 = 0\n"),
        ("    while fd < maxFd {\n", "    for fd in 0 ..< maxFd {\n"),
        ("            postboxLog(\"f: \\(string)\")\n        }\n        \n        fd += 1\n", "            postboxLog(\"f: \\(string)\")\n        }\n"),
    ],
}

for name, edits in EDITS.items():
    path = Path(sys.argv[1]) / name
    text = path.read_text()
    for old, new in edits:
        if text.count(old) != 1:
            sys.exit(f"{name}: {text.count(old)} matches for {old!r}")
        text = text.replace(old, new)
    path.write_text(text)

credentials = Path(sys.argv[2]) / "packages/ApiCredentials/Sources/ApiCredentials"
for path in credentials.glob("*.swift"):
    text = path.read_text()
    if "apiHash" in text:
        text = text.replace('return Int32(ProcessInfo.processInfo.environment["TELEGRAM_API_ID"] ?? "") ?? 9', "return 9")
        text = text.replace('return ProcessInfo.processInfo.environment["TELEGRAM_API_HASH"] ?? ""', 'return "sample"')
        path.write_text(text)
