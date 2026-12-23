set -euo pipefail
BASE=63efc19c43c895f958b8db701bce1b313ea54de7
work=$(mktemp -d)
root=$(git rev-parse --show-toplevel)
stage="$root/Devkit/gpui/src/desktop/stage.rs"
cp "$stage" "$work/stage.rs"
trap 'cp "$work/stage.rs" "$stage"' EXIT
page() {
  cat <<LOOM
VStack(spacing: 10, alignment: .leading) {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#34C76F", "#3DA1FD"], angle: 45).frame(width: 340, height: 74).cornerRadius(14)
        Text { Span("The code is "); Span("123456 and a longer secret that wraps")$1; Span(" and the rest of the message, which covers two more lines.") }.font(size: 15).color(.text).frame(width: 316).padding(12)
        Rect().fill("#FF3B3060").frame(width: 60, height: 40).margin(leading: 90, top: 16)
        Text("Above").font(size: 17, weight: "bold").color("#FFFFFF").margin(leading: 96, top: 26)
    }.frame(width: 340, height: 74)
    HStack(spacing: 10) {
        ZStack {
            Rect().gradient(colors: ["#446688", "#AA5533"], angle: 90).frame(width: 165, height: 120)
            ZStack { Text("Tap").font(size: 13).color("#FFFFFF").padding(h: 12, v: 6).background("#00000090").cornerRadius(13) }.frame(width: 165, height: 120)$2
        }.frame(width: 165, height: 120).cornerRadius(12).clip()
        Rect().fill("#222222").frame(width: 165, height: 120)$3
    }
}.padding(14).background(.background)
LOOM
}
page '.spoiler()' '.particles(style: "spoiler", revealed: false)' '.particles(style: "spoiler", stationary: true, revealed: false)' > "$work/dust.loom"
page '' '' '' > "$work/plain.loom"
render() {
  mkdir -p "$work/$1"
  for theme in Day Night; do
    for scale in 1 1.5 2; do
      for wait in 0 0.4 1.3; do
        LoomDesktop "$work/dust.loom" --size 368x242 --scale $scale --theme $theme --wait $wait --shot "$work/$1/$theme-$scale-$wait.png"
      done
    done
  done
}
library() { (cd "$root/Devkit/gpui" && cargo rustc --release --locked --lib --crate-type cdylib --features capture -- -C "link-arg=-Wl,-soname,libloom_gpui.so" 2>&1 | tail -1); }
specks() { (cd "$root/Devkit/gpui" && cargo test --release --locked --features capture --lib -- speck_tests 2>&1 || true) | grep -E "^test |error(\[|:)" | sort -u || echo "no result"; }
swap() { grep -qF "$1" "$work/stage.rs" || { echo "MISSING: $1"; exit 1; }; FROM="$1" TO="$2" perl -0pe 's/\Q$ENV{FROM}\E/$ENV{TO}/' "$work/stage.rs" > "$stage"; }
group='items.chunk_by(|a, b| a.is_speck() && b.is_speck() && a.clip == b.clip)'
render after
LoomDesktop "$work/plain.loom" --size 368x242 --scale 2 --theme Day --wait 0.4 --shot "$work/plain.png"
cmp -s "$work/plain.png" "$work/after/Day-2-0.4.png" && echo "NO DUST in the picture" || echo "DUST is in the picture"
git -C "$root" fetch --quiet --depth=1 https://github.com/TelegramMessenger/Loom.git "$BASE"
git -C "$root" show FETCH_HEAD:Devkit/gpui/src/desktop/stage.rs > "$stage"
grep -c is_speck "$stage" || echo "BASE $BASE has no groups"
library
render before
same=0; total=0
for picture in "$work"/after/*.png; do
  total=$((total + 1))
  if cmp -s "$picture" "$work/before/$(basename "$picture")"; then same=$((same + 1)); else echo "DIFF $(basename "$picture")"; fi
done
echo "SAME $same of $total pictures of spoilers, bytes compared"
swap "$group" 'items.chunk_by(|_, _| false)'
echo "BREAK no groups:"; specks
swap "$group" 'items.chunk_by(|a, b| a.is_speck() && b.is_speck())'
echo "BREAK clips ignored:"; specks
swap 'specks.iter().for_each(' 'specks.iter().rev().for_each('
echo "BREAK order inside a group reversed:"; specks
for theme in Day Night; do cp "$work/after/$theme-2-0.4.png" "$OUT/spoilers-$theme.png"; done
