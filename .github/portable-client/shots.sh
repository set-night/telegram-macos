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
{
    uname -a; grep -i 'seccomp\|NoNewPrivs' /proc/self/status; cat /sys/kernel/security/lsm
    echo "== the helper alone"; "$client/MediaPlaybackHelper" < /dev/null; echo "exit $?"
    ldd "$client/MediaPlaybackHelper" | grep 'not found'
    for wait in "--wait 3 --wait 3 --wait 3" "$play"; do
        echo "== $wait"
        "$client/ClientApp" --root "$(mktemp -d)" --sample --size 1100x760 --wait 8 --click 150,85 $wait --shot /tmp/diagnosis.png > /tmp/client.log 2>&1 < /dev/null &
        pid=$!
        while kill -0 $pid 2>/dev/null; do
            for p in /proc/[0-9]*; do [ "$(cat $p/comm 2>/dev/null)" = MediaPlaybackHe ] && echo "helper ${p#/proc/} $(awk '/^State|^Seccomp:|^PPid/{printf "%s ", $2}' $p/status 2>/dev/null)"; done
            sleep 0.1
        done | sort | uniq -c
        wait $pid; echo "client exit $?"; cat /tmp/client.log
    done
} 2>&1 | tee "$out/diagnosis.log"
exit $status
