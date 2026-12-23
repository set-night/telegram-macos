set -o pipefail
cd ../..
swift test --filter Loom3DPortableTests 2>&1 | tee "$RUNNER_TEMP/all.txt" | tail -40 > "$OUT/loom3d.txt"; code=$?
grep -E 'error:' "$RUNNER_TEMP/all.txt" >> "$OUT/loom3d.txt"; exit $code
