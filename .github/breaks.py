import subprocess, sys
W = "Sources/LoomCore/WaveformModel.swift"
breaks = [
    (W, "if upper > lower {", "if upper >= lower {"),
    (W, "max(0, min(progress, trim.upperBound)", "(min(progress, trim.upperBound)"),
    (W, "min(m.maxHeight, max(m.minHeight, peaks[i] * m.maxHeight))", "peaks[i] * m.maxHeight"),
    (W, "min(m.radius, m.bar / 2, h / 2)", "m.radius"),
    (W, "floor((width + m.gap) / step)", "floor(width / step)"),
    (W, "max(0, min(1, $0.asDouble ?? 0))", "$0.asDouble ?? 0"),
    (W, "return lower == 0 && upper == 0 ?", "return lower == 0 ?"),
    (W, "min(progress, trim.upperBound) - trim.lowerBound", "progress - trim.lowerBound"),
    (W, "m.alignsToBottom ? height - h", "m.alignsToBottom ? 0"),
    (W, "trim.contains(x + m.bar / 2)", "trim.contains(x + m.bar)"),
]
missed = 0
for path, old, new in breaks:
    text = open(path).read()
    assert text.count(old) == 1, (path, old, text.count(old))
    open(path, "w").write(text.replace(old, new))
    run = subprocess.run(["swift", "test", "--filter", "WaveformModelTests"], capture_output=True, text=True)
    open(path, "w").write(text)
    out = run.stdout + run.stderr
    failed = sorted({l.split(" : ")[1].split(" ")[0] if " : " in l else l for l in out.splitlines() if "error: " in l and ".swift:" in l and " : XCT" in l})
    ran = "Executed " in out
    ok = run.returncode != 0 and ran
    missed += not ok
    print(("caught " if ok else "MISSED ") + ("" if ran else "(did not run) ") + path.split("/")[-1] + ": " + old.strip()[:80] + "  " + ", ".join(failed)[:160], flush=True)
    if not ran: print(out[-1500:])
print("missed", missed, "of", len(breaks))
sys.exit(1 if missed else 0)
