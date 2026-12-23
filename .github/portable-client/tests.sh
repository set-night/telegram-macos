#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/env.sh"
. "$OLDPWD/.github/portable-client/options"
[ -n "$tests" ] || exit 0
export LD_LIBRARY_PATH=$root/libs
swift test --filter "$tests"
file=$root/tree/Sources/ClientApp/ClientApp.swift
cp "$file" /tmp/ClientApp.swift
sed -i '/window.value("finding").isTruthy, !window.value("searching").isTruthy/d' "$file"
if cmp -s "$file" /tmp/ClientApp.swift; then echo "REVERSE: nothing was removed"; exit 1; fi
echo "REVERSE: without the fix"
if swift test --filter 'testLeavingTheSearchWithItsArrowLeavesItsField' 2>&1; then echo "REVERSE: the test still passes"; reverse=1; else echo "REVERSE: the test fails without the fix"; reverse=0; fi
cp /tmp/ClientApp.swift "$file"
exit $reverse
