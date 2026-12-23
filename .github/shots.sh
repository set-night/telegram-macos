#!/bin/bash
root=$(git rev-parse --show-toplevel)
f=$root/Sources/LoomCore/PinnedHeader.swift
cp "$f" "$RUNNER_TEMP/PinnedHeader.swift"
python3 - "$f" <<'P' || exit 1
import sys
path = sys.argv[1]
text = open(path).read()
old = "{ !loops.isEmpty && loops.contains(loop.node) }"
if text.count(old) != 1: sys.exit("CANNOT CHANGE")
open(path, "w").write(text.replace(old, "{ true }"))
P
echo "== BREAK every loop is searched for a header"
swift test --filter PinnedHeaderTests 2>&1 | grep -E "error:|Executed|Compiling failed" | sort -u | head
cp "$RUNNER_TEMP/PinnedHeader.swift" "$f"
