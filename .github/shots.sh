set -eo pipefail
swift --version
for c in debug release; do swift test --package-path ../../packages/LockdownMode -c $c -Xswiftc -enable-testing 2>&1 | tee "$OUT/$c.txt"; done
