set -o pipefail
cd ../gpui
cargo test --release --locked --features capture --lib -- desktop::window desktop::field --test-threads=1 2>&1 | tee "$OUT/rust.txt"
exit ${PIPESTATUS[0]}
