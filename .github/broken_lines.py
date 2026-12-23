import os, pathlib, re, subprocess, tempfile
root = pathlib.Path.cwd()
stand = root / ".github/stand"
source = (root / "Sources/LoomCore/ClusterLine.swift").read_text()
tests = (root / "Tests/LoomTests/TextFlowTests.swift").read_text()
portable = re.sub(r"(?ms)^    #if canImport\(AppKit\) && canImport\(CoreText\)\n    private final class CoreTextShaper.*?^    #endif\n", "", tests)
names = re.findall(r"func (test\w+)", portable)
work = pathlib.Path(tempfile.mkdtemp())
(work / "TextFlowTests.swift").write_text(portable)
(work / "main.swift").write_text("import XCTest\nextension TextFlowTests { static var all: [(String, (TextFlowTests) -> () throws -> Void)] { [\n"
                                 + "".join(f'("{n}", {n}),\n' for n in names) + "] } }\nXCTMain([testCase(TextFlowTests.all)])\n")
parts = [str(stand / f"{n}.swift") for n in ("stubs", "font", "ordered", "shaping", "trunc", "TextFlow", "TextBaseline")]

def run(text):
    (work / "ClusterLine.swift").write_text(re.sub(r"(?m)^import LoomGeometry$", "", text))
    for command in (["swiftc", "-Onone", "-enable-testing", "-parse-as-library", "-package-name", "loom", "-module-name", "LoomCore", "-emit-module", "-emit-module-path", "LoomCore.swiftmodule", "-c", "-wmo", "-o", "core.o", *parts, "ClusterLine.swift"],
                    ["swiftc", "-Onone", "-module-name", "Tests", "-I", ".", "main.swift", "TextFlowTests.swift", "core.o", "-o", "tests"]):
        made = subprocess.run(command, cwd=work, capture_output=True, text=True)
        if made.returncode: return "NOT BUILT", [l for l in (made.stdout + made.stderr).splitlines() if "error:" in l][:3]
    try: done = subprocess.run(["./tests"], cwd=work, capture_output=True, text=True, errors="replace", timeout=300)
    except subprocess.TimeoutExpired: return "CAUGHT", ["does not end"]
    out = done.stdout + done.stderr
    failed = sorted(set(re.findall(r"TextFlowTests\.(test\w+) : ", out)))
    total = re.findall(r"Executed (\d+) tests, with (\d+)", out)
    if done.returncode == 0: return "PASSED", [f"{total[-1][0]} tests" if total else "no count"]
    return "CAUGHT", failed or [f"stops with {done.returncode}"]

word, detail = run(source)
print("UNCHANGED ClusterLine", word, *detail, flush=True)
bad = word != "PASSED"
for line in (root / ".github/mutations.txt").read_text().splitlines():
    if not line.strip(): continue
    old, new = line.split("\t")
    assert source.count(old) == 1, old
    word, detail = run(source.replace(old, new))
    bad |= word != "CAUGHT"
    print("BROKEN ClusterLine", {"PASSED": "SURVIVED"}.get(word, word), "|", old.strip()[:70], "=>", new.strip()[:70], "|", *detail, flush=True)
raise SystemExit(bad)
