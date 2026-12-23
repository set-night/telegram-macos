#!/bin/bash
set -uo pipefail
client=$1 out=$2 status=0
play=$(printf -- '--wait 0.3 %.0s' {1..10})
mkdir -p "$out"
while read -r name steps; do
    [ -n "$name" ] || continue
    eval "words=($steps)"
    data=$(mktemp -d)
    timeout 300 "$client/ClientApp" --root "$data" --sample --size 1100x760 --wait 4 "${words[@]}" --shot "$out/$name.png" < /dev/null 2>&1 | grep -v "no such table: t19" | tee "$out/$name.log"
    [ -s "$out/$name.png" ] || { echo "::error::$name has no picture"; status=1; }
done < "$(dirname "$0")/shots.txt"
exit $status
