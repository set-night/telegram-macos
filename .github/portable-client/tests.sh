#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/env.sh"
. "$OLDPWD/.github/portable-client/options"
[ -n "$tests" ] || exit 0
export LD_LIBRARY_PATH=$root/libs
swift test --filter "$tests"
