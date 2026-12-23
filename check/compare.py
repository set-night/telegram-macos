import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
PACKAGE = Path("packages/PlatformServices")
SOURCES = PACKAGE / "Sources/PlatformWindows"
TESTS = PACKAGE / "Tests/PlatformWindowsTests"
PATCHES = {
    "1441": ("WindowsAppearance", "844afab687cc053f716600c360ffc3b7fee0a6de"),
    "1802": ("WindowsApplication", "bd735d35d70a3b98bbd49b8464ed3ef3c866f3b0"),
}
TEST_BLOBS = {
    "WindowsAppearanceTests": "c66e043dd0b9f2642ee985dc46b529c6aabaf9bf",
    "WindowsApplicationTests": "0bc4251c4dc027d219b4d13fab54f343318cc5ff",
    "WindowsWindowWatchTests": "90abccee2863c17605661a2c4b07d7418599acd6",
}
APPEARANCE = "WindowsAppearanceTests.testOverlappingRefreshKeepsTheLatestSettings"
OUTER = "WindowsApplicationTests.testClosingOuterModalLeavesTheNextEventQueued"
NATIVE = "WindowsApplicationTests.testNativeClosingOuterModalLeavesTheNextEventQueued"
FIRST = "WindowsApplicationTests.testFirstModalResponseWinsWhenClosingAndAnsweringInOneEvent"
QUIT = "WindowsApplicationTests.testQuittingFinishesEveryUnansweredModal"
CLOSE_FAILURES = [(7, -1001), (0, 1), (-1001, 7)]
EXPECTED = {
    "1441": {APPEARANCE: [("light", "dark"), None, (2, 1), (2, 1), ("light", "dark"), None, (4, 1), (4, 1)]},
    "1802": {OUTER: CLOSE_FAILURES, NATIVE: CLOSE_FAILURES, FIRST: [(4, -1001)], QUIT: [(3, -1001)] * 2},
}


def require(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def git(*args):
    return subprocess.check_output(["git", *args], text=True, timeout=30).strip()


def blob(path):
    return git("hash-object", "--no-filters", path)


def prepare():
    for name, digest in {
        "1441.patch": "fd44613d268fc2f22b476dc483db049a0d9542c48dc64525d16dc9f4213598a8",
        "1802.patch": "71d0a2b85bd25f2f22d065434e5ee0503dd5586118a9ae3d63715035f312ed0e",
        "hwnd-only.diff": "246d8d5a014b24ed7dcf504412c920ae34d76d9aeb48950c2068016646e8f3c0",
    }.items():
        require(hashlib.sha256((HERE / name).read_bytes()).hexdigest() == digest, name)
    for issue, (name, _) in PATCHES.items():
        git("apply", "--include=" + (TESTS / (name + "Tests.swift")).as_posix(), HERE / (issue + ".patch"))
    require(blob(TESTS / "WindowsApplicationTests.swift") == "01526e4e5102be5ff678f23b89ffd984d7949956", "Application tests")
    git("apply", HERE / "hwnd-only.diff")
    names = set()
    for suite, oid in TEST_BLOBS.items():
        path = TESTS / (suite + ".swift")
        require(blob(path) == oid, suite)
        names.update(suite + "." + n for n in re.findall(r"func (test\w+)\(", path.read_text(encoding="utf-8")))
    require(len(names) == 32 and NATIVE in names, "Incomplete Windows test inventory")
    manifest = PACKAGE / "Package.swift"
    text = manifest.read_text(encoding="utf-8").replace("swift-tools-version:5.5", "swift-tools-version:5.6")
    template = Path("tools/test-linux-parsers").read_text(encoding="utf-8").split('FILTER = """', 1)[1].split('"""', 1)[0]
    text += template % ('["PlatformServices", "PlatformWindows", "PlatformWindowsTests"]', '[]', '[]')
    manifest.write_bytes(text.encode())
    require(blob(manifest) == "632272be17104a78bb911e407619d70e21e1c401", "Unexpected test manifest")
    return names


def select(fixes):
    for issue, (name, fixed) in PATCHES.items():
        path = SOURCES / (name + ".swift")
        git("restore", "--worktree", "--", path)
        if issue in fixes:
            git("apply", "--include=" + path.as_posix(), HERE / (issue + ".patch"))
        require(blob(path) == (fixed if issue in fixes else git("rev-parse", ":" + path.as_posix())), name)


def validate(log, code, names, fixes):
    expected = {test: errors for issue, tests in EXPECTED.items() if issue not in fixes for test, errors in tests.items()}
    require(code == (1 if expected else 0), f"Unexpected swift test exit {code}")
    active = None
    seen = set()
    failures = []
    for line in log.splitlines():
        if line.startswith("Test Case "):
            match = re.search(r"\b(Windows\w+Tests)[. ](test\w+)\b.*?\b(started|passed|failed|skipped)\b", line)
            require(match, line)
            suite, method, status = match.groups()
            name = suite + "." + method
            require(name in names and name not in seen, line)
            if status == "started":
                require(active is None, line)
                active = name
                failures = []
            else:
                require(active == name and status == ("failed" if name in expected else "passed"), line)
                require(failures == expected.get(name, []), f"{name} unexpected assertions {failures}")
                seen.add(name)
                active = None
        elif re.search(r"\berror:|\bfatal error\b|unexpected signal|failed to build|\bXCTAssert\w* failed|\bXCTFail\b|\bcrashed\b", line, re.I):
            require(active in expected and active in line, line)
            if re.search(r"XCTAssertTrue failed\s*-?\s*$", line):
                failures.append(None)
            else:
                match = re.search(r'XCTAssertEqual failed: \("([^"]+)"\) is not equal to \("([^"]+)"\)\s*-?\s*$', line)
                require(match, line)
                failures.append(tuple(int(x) if re.fullmatch(r"-?\d+", x) else x for x in match.groups()))
    require(active is None and seen == names and NATIVE in seen, f"Missing tests {names - seen}")
    total = sum(map(len, expected.values()))
    totals = re.findall(r"Executed 32 tests?, with (\d+) failures? \((\d+) unexpected\)", log)
    require(totals and set(totals) == {(str(total), "0")}, "Unexpected XCTest summary")
    return len(expected)


def run(names, fixes):
    label = "+".join(fixes) or "base"
    select(fixes)
    print(f"Comparing {label}", flush=True)
    args = ["swift", "test", "-j", "2", "-Xcxx", "-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH",
            "--filter", "Windows(Appearance|Application|WindowWatch)Tests"]
    child = subprocess.Popen(args, cwd=PACKAGE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        data, _ = child.communicate(timeout=180)
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/PID", str(child.pid), "/T", "/F"], timeout=10, check=False)
        raise RuntimeError(f"Timeout on {label}")
    log = data.decode("utf-8", errors="replace")
    print(log, flush=True)
    count = validate(log, child.returncode, names, fixes)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
        print(f"- {label} verified all 32 tests including HWND, {count} expected failing cases.", file=summary)


def main():
    require(sys.platform == "win32", "Windows runner required")
    version = subprocess.check_output(["swift", "--version"], text=True, timeout=20)
    print(version, flush=True)
    require(re.search(r"Swift version 6\.4\.4(?![.\d])", version) and re.search(r"x86_64-.*windows-msvc", version), "Wrong Swift toolchain")
    names = prepare()
    for fixes in [(), ("1441",), ("1802",), ("1441", "1802")]:
        run(names, fixes)


if __name__ == "__main__":
    main()
