#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/env.sh"
swift --version
time swift build "$@"
