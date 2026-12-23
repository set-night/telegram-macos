#!/bin/bash
set -euo pipefail
out=$1
. "$(dirname "$0")/env.sh"
products=$(swift build --show-bin-path)
rm -rf "$out"
mkdir -p "$out"
cp "$products"/{ClientApp,ImageDecodeHelper,MediaPlaybackHelper} $root/libs/libloom_gpui.so "$out/"
ldd "$out"/{ClientApp,ImageDecodeHelper,MediaPlaybackHelper} | awk '$3 ~ "/usr/lib/swift/"{print $3}' | sort -u | xargs cp -t "$out/"
strip "$out"/{ClientApp,ImageDecodeHelper,MediaPlaybackHelper,libloom_gpui.so}
for bundle in "$products"/*.bundle "$products"/*.resources; do
    [ ! -e "$bundle" ] || cp -R "$bundle" "$out/"
done
cp -R app "$out/app"
du -sh "$out"
