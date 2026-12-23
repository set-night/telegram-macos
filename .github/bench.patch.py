import re, sys, pathlib
root = pathlib.Path(sys.argv[1])
p = root / "Devkit/desktop/Sources/LoomDesktop/Bench.swift"
s = p.read_text()
if "LOOM_NIGHT" not in s:
    s = s.replace("        screen.clock.uptime = { 0 }\n    }\n", "        screen.clock.uptime = { 0 }\n        if ProcessInfo.processInfo.environment[\"LOOM_NIGHT\"] != nil { screen.repaint(dark: true) }\n    }\n", 1)
    s = s.replace("        if index == 0 { (usage, began) = (Usage(), .now) }\n", "        if index == 0 { benchMark(); (usage, began) = (Usage(), .now) }\n", 1)
    s = s.replace("    private func finish() {\n", "    private func finish() {\n        benchMark()\n", 1)
    s = s.replace("struct Usage {", "@_silgen_name(\"loom_bench_mark\") @inline(never) @_optimize(none) public func benchMark() { benchMarks += 1 }\npublic var benchMarks = 0\n\nstruct Usage {", 1)
    p.write_text(s)
print(s.count("benchMark"), s.count("LOOM_NIGHT"))
