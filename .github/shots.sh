set -euo pipefail
BASE=4a8888988ff66bd3ca4a4fcd712f42c84d1cb8e6
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
wall=Sources/LoomDesktop/Wallpaper.swift
tests=Tests/LoomDesktopTests/WallpaperVectorTests.swift
soft=../gpui/src/desktop/stage/soft.rs
tile=../gpui/src/desktop/stage/soft/tile.rs
mine="Devkit/desktop/$wall Devkit/desktop/$tests Devkit/desktop/Sources/CLoomHost/host.c Devkit/desktop/Sources/CLoomHost/include/loom_host.h Devkit/gpui/src/desktop/stage/soft.rs Devkit/gpui/src/desktop/stage/soft/tile.rs"
bad=0
restore() { git -C "$root" checkout --quiet HEAD -- $mine; }
trap restore EXIT
wrong() { echo "WRONG $*"; bad=1; }

mkdir -p "$work/icons"
cp ../media/fixtures/sample.jpg "$work/photo.jpg"
echo '{"photo": "photo.jpg"}' > "$work/media.json"
python3 - > "$work/icons/doodle.svg" <<'P'
import math
def star(x, y, r):
    return "M" + "L".join(f"{x + math.sin(k * math.pi / 5) * (r if k % 2 == 0 else r * 0.45):.2f} {y - math.cos(k * math.pi / 5) * (r if k % 2 == 0 else r * 0.45):.2f}" for k in range(10)) + "Z"
out = ['<svg xmlns="http://www.w3.org/2000/svg" width="200" height="400" viewBox="0 0 200 400">']
for row in range(8):
    for column in range(4):
        x, y, kind = 25 + column * 50, 25 + row * 50 + (column % 2) * 12, (row * 3 + column) % 4
        if kind == 0: out.append(f'<path d="{star(x, y, 16)}"/>')
        elif kind == 1: out.append(f'<circle cx="{x}" cy="{y}" r="12" fill="none" stroke="#000" stroke-width="3"/><circle cx="{x}" cy="{y}" r="5"/>')
        elif kind == 2: out.append(f'<path d="M{x - 15} {y}Q{x - 7} {y - 18} {x} {y}T{x + 15} {y}" fill="none" stroke="#000" stroke-width="4" stroke-linecap="round"/>')
        else: out.append(f'<rect x="{x - 11}" y="{y - 11}" width="16" height="16" rx="4"/><rect x="{x - 4}" y="{y - 4}" width="16" height="16" rx="4" fill-opacity="0.5"/>')
print("".join(out) + "</svg>")
P
four='"#7FA381", "#FFF5C5", "#336F55", "#FBE37D"'
page() { echo "ZStack { Rect().gradient(colors: [$2], type: \"wallpaper\"$3).frame(width: 220, height: 160)$4 }.fillWidth().fillHeight()" > "$1"; }
same() {
  local folder=$1 number=0
  mkdir -p "$folder"
  while IFS='|' read -r art colors options modifiers; do
    number=$((number + 1))
    page "$work/page.loom" "$colors" "$options" "$modifiers"
    for theme in Day Night; do
      if [ "$art" = photo ]; then files="--media $work/media.json"; else files="--icons $work/icons"; fi
      LoomDesktop "$work/page.loom" $files --size 240x180 --theme $theme --shot "$folder/$art-$number-$theme.png" < /dev/null
    done
  done <<LIST
photo|$four|, pattern: "photo"|
photo|$four|, pattern: "photo", intensity: 100|
photo|$four|, pattern: "photo", intensity: -20|.opacity(0.6)
photo|$four|, pattern: "photo", invert: true|
photo|$four|, pattern: "photo", invert: false|.cornerRadius(40)
photo|$four|, pattern: "photo", invert: false, patternSize: [90, 500]|
photo|$four|, pattern: "photo", invert: false, canvas: [300, 300]|
photo|"#6080a0"|, pattern: "photo"|
photo||, pattern: "photo"|
doodle|$four|, pattern: "doodle", invert: true|
doodle|"#6080a0"|, pattern: "doodle"|
doodle||, pattern: "doodle"|.opacity(0.6)
plain|$four||
LIST
}
look() {
  echo "Rect().gradient(colors: [$four], type: \"wallpaper\", pattern: \"doodle\", patternSize: [200, 400]).fillWidth().fillHeight()" > "$work/look.loom"
  for theme in Day Night; do LoomDesktop "$work/look.loom" --icons "$work/icons" --size 320x420 --theme $theme --shot "$OUT/$1-$theme.png"; done
}
run() { swift test --filter "WallpaperVectorTests|WallpaperTests" > "$work/test.log" 2>&1; }
failed() { grep -oE "error: -?\[?[A-Za-z.]*Wallpaper[A-Za-z]*Tests[. ][A-Za-z]+" "$work/test.log" | grep -oE "test[A-Za-z]+" | sort | uniq -c | tr -s ' \n' ' '; }
swift_break() {
  local name=$1; shift
  perl -0pi -e "$1" $wall
  if git -C "$root" diff --quiet HEAD -- "Devkit/desktop/$wall"; then wrong "NOT APPLIED $name"; return; fi
  if ! swift build --build-tests > "$work/build.log" 2>&1; then wrong "DOES NOT BUILD $name"; grep error: "$work/build.log" | head -5
  elif run; then wrong "SURVIVED $name"
  else echo "CAUGHT $name:$(failed)"; fi
  restore
}
rust_break() {
  local name=$1; shift
  perl -0pi -e "$1" $tile
  if git -C "$root" diff --quiet HEAD -- "Devkit/gpui/src/desktop/stage/soft/tile.rs"; then wrong "NOT APPLIED $name"; return; fi
  if (cd ../gpui && cargo test --release --locked --features capture --lib -- soft::tile > "$work/test.log" 2>&1); then wrong "SURVIVED $name"
  elif grep -q "^test result: FAILED" "$work/test.log"; then echo "CAUGHT $name:$(grep -oE '^test .*FAILED' "$work/test.log" | sed 's/.*:://; s/ \.\.\. FAILED//' | sort | tr '\n' ' ')"
  else wrong "DOES NOT BUILD $name"; grep -E "^error" "$work/test.log" | head -5; fi
  restore
}

look after
same "$work/after"

run || { wrong "the tests of this commit"; tail -20 "$work/test.log"; }
swift_break "columns" 's/(tile: first, columns: )tiles\.count(, radii, opacity: pattern\.opacity, raster)/${1}1$2/'
swift_break "intensity" 's/opacity: pattern\.opacity, raster: raster/opacity: 1, raster: raster/'
swift_break "opacity of the view" 's/Float\(opacity \* alpha\)/Float(opacity)/'
swift_break "corners" 's/Float\(c\.tl\), Float\(c\.tr\), Float\(c\.br\), Float\(c\.bl\)/0, 0, 0, 0/'
swift_break "drawn over instead of mixed" 's/c\.pattern\(blend, bounds.*?stretched\)/tiles.forEach { stretched(c, \$0) }; _ = (raster, blend)/s'
swift_break "tile size follows every frame" 's/if name != asked\.name \|\| /if true || /'
rust_break "recorded shapes stay in the frame" 's/s\.frame\.items\.truncate\(start\);//'
rust_break "tile is kept forever" 's/std::mem::take\(&mut held\.painted\)/held.painted/'
rust_break "no whole pixels" 's/\(\(side \* resolution\)\.round\(\)\.max\(1\.\) - 0\.01\) \/ resolution/side + 1.0 \/ resolution/'
rust_break "recorded outlines are not forgotten" 's/s\.layers\.drawn\.retain\(.*?\);//'

git -C "$root" fetch --quiet --depth=1 https://github.com/TelegramMessenger/Loom.git "$BASE"
git -C "$root" checkout --quiet FETCH_HEAD -- Devkit/desktop/$wall Devkit/desktop/Sources/CLoomHost/host.c Devkit/desktop/Sources/CLoomHost/include/loom_host.h Devkit/gpui/src/desktop/stage/soft.rs
perl -0pi -e 's/\n    func testATileIsDrawnAgainOnlyForMorePixels.*\n    }\n}\n/\n}\n/s' $tests
(cd ../gpui && cargo rustc --release --locked --lib --crate-type cdylib --features capture -- -C "link-arg=-Wl,-soname,libloom_gpui.so" 2>&1 | tail -2)
swift build --product LoomDesktop 2>&1 | tail -2
look before
same "$work/before"
if run; then wrong "the new tests pass on $BASE"; else echo "BASE $BASE fails:$(failed)"; fi
echo "BASE failed comparisons by file:$(grep -oE ' - (svg|png)' "$work/test.log" | sort | uniq -c | tr -s ' \n' ' ')"
if grep -qE "error: .* - png" "$work/test.log"; then wrong "a raster comparison fails on $BASE"; fi
grep -E "Executed [0-9]+ tests" "$work/test.log" | tail -1 || tail -20 "$work/test.log"
count=0
for picture in "$work"/before/*.png; do
  name=$(basename "$picture")
  if cmp -s "$picture" "$work/after/$name"; then count=$((count + 1)); else wrong "DIFF $name"; cp "$picture" "$OUT/diff-before-$name"; cp "$work/after/$name" "$OUT/diff-after-$name"; fi
done
echo "SAME $count of $(ls "$work/before" | wc -l): raster patterns, vector patterns that are drawn over the colors, no pattern"
cmp -s "$OUT/before-Day.png" "$OUT/after-Day.png" && wrong "Day looks as before" || echo "DIFF Day, expected"
cmp -s "$OUT/before-Night.png" "$OUT/after-Night.png" && echo "SAME Night, expected" || wrong "Night looks different"
ls -la "$OUT"
rm -r "$work"
exit $bad
