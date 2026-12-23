cd ../..
swift test --filter LoomToolsPortableTests 2>&1 | tail -15 | tee "$OUT/tools.txt"
