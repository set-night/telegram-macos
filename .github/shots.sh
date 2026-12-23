set -eo pipefail
swift --version
swift build --package-path ../../check 2>&1 | grep -v "^\[" | tail -30
"$(swift build --package-path ../../check --show-bin-path)/check" ../../check/data | tee "$OUT/result.txt"
