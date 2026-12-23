set -o pipefail
swift --version
cd ../../packages; failed=0
echo "##### base"; swift test --package-path LoomStoreBase --filter LoomDeveloperBridgeTests.MCPTests 2>&1 | tee "$OUT/base.txt" | grep -E "Test Case|error|Executed" 
for c in debug release; do echo "##### $c"; swift test --package-path LoomStore -c $c -Xswiftc -enable-testing --filter LoomDeveloperBridgeTests 2>&1 | tee "$OUT/$c.txt" | grep -E "Test Case.*(passed|failed|skipped)|error|Executed" || failed=1; done
exit $failed
