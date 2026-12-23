#!/bin/bash
set -euo pipefail
tree=$1
libs=$(dirname "$tree")/libs
cd "$tree"
sum=$(find native playback host engine -type d -name target -prune -o -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
if [ "$(cat "$libs/sources" 2>/dev/null)" = "$sum" ]; then
    echo "the Rust sources are unchanged"
    exit 0
fi
[ -x "$CARGO_HOME/bin/cargo" ] || curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain 1.100.0 --no-modify-path
export PATH=$CARGO_HOME/bin:$PATH
cargo build --release --locked --manifest-path native/Cargo.toml
cargo build --release --locked --lib --manifest-path host/media/Cargo.toml
cargo build --release --locked --lib --manifest-path playback/Cargo.toml
(cd host/gpui && cargo rustc --locked --release --lib --crate-type cdylib --features capture -- -C link-arg=-Wl,-soname,libloom_gpui.so)
mkdir -p "$libs"
rsync -c native/target/release/libclient_native.a host/media/target/release/libloom_media.a playback/target/release/libclient_playback.a host/gpui/target/release/libloom_gpui.so "$libs/"
echo "$sum" > "$libs/sources"
