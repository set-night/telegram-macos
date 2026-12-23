set -euo pipefail
BASE=4a8888988ff66bd3ca4a4fcd712f42c84d1cb8e6
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
restore() { git -C "$root" checkout --quiet HEAD -- Devkit/desktop/Sources; }
trap restore EXIT

echo '[{"name":"ui","summary":"","functions":[{"name":"shake","summary":"","kind":"action","access":"user","parameters":["id","silent"],"optional":1},{"name":"shakeWhole","summary":"","kind":"action","access":"user","parameters":["id"]}]}]' > "$work/TelegramLibraries.json"
: > "$work/prelude.loom"
cat > "$work/form.loom" <<'L'
import ui
state name = ""
state last = ""
state code = "25"
VStack(spacing: 12) {
    TextField("First name", text: $name).id("name").frame(width: 268, height: 36)
    TextField("Last name", text: $last).id("last").frame(width: 268, height: 36)
    CodeField(count: 5, code: $code).id("code").frame(width: 268, height: 44)
    Text("Next").color("#FFFFFF").padding(10).frame(width: 268).background(.accent).cornerRadius(10).textAlign(.center).onTap { ui.shake("name"); ui.shake("code", true) }
}.padding(16).fillWidth().fillHeight().background(.groupedBackground)
L
sed 's/; ui.shake("code", true)//' "$work/form.loom" > "$work/name.loom"
shot() { timeout 90 LoomDesktop "$@" < /dev/null; }
form() {
  for theme in Day Night; do
    shot "$work/form.loom" --prelude "$work/prelude.loom" --size 300x216 --scale 2 --theme $theme --click 150,180 --wait 0.04 --shot "$OUT/$1-middle-$theme.png"
    shot "$work/name.loom" --prelude "$work/prelude.loom" --size 300x216 --scale 2 --theme $theme --click 150,180 --wait 1 --shot "$work/$1-over-$theme.png"
    shot "$work/name.loom" --prelude "$work/prelude.loom" --size 300x216 --scale 2 --theme $theme --click 150,180 --wait 0.04 --shot "$work/$1-name-$theme.png"
  done
}
rest() {
  mkdir -p "$work/$1"
  for file in demo/*.loom fixtures/*.loom; do
    for theme in Day Night; do
      shot "$file" --size 400x600 --theme $theme --shot "$work/$1/$(basename "$file" .loom)-$theme.png" > /dev/null 2>&1 || true
    done
  done
}
tried() {
  local name=$1 file=Sources/LoomDesktop/$2
  perl -0pi -e "$3" "$file"
  if git -C "$root" diff --quiet HEAD -- "Devkit/desktop/$file"; then echo "NOT APPLIED $name"; return; fi
  if ! swift build --build-tests > "$work/build.log" 2>&1; then echo "DOES NOT BUILD $name"; grep error: "$work/build.log" | head -3 || true
  elif swift test --skip-build --filter ShakeTests > "$work/test.log" 2>&1; then echo "SURVIVED $name"
  else echo "CAUGHT $name: $(grep -oE 'ShakeTests\.test[A-Za-z]+' "$work/test.log" | sort | uniq -c | awk '$1 > 2 { print $2 }' | sed 's/ShakeTests\.//' | tr '\n' ' ')"; fi
  restore
}

form after
rest after
rest again
tried "reduced motion is ignored" Shakes.swift 's/reducesMotion \|\| \$0\.element == nil/\$0.element == nil/'
tried "a second call does not restart" Shakes.swift 's/        motions\.removeAll \{ \$0\.element === e && \$0\.cell == cell \}\n//'
tried "no frames are asked for" Shakes.swift 's/        again\(1\.0 \/ 60\)\n//'
tried "another reach" Shakes.swift 's/reach = 3\.0/reach = 4.0/'
tried "a group is shaken itself" Shakes.swift 's/if e\.kind\.isTransparent \{/if false {/'
tried "the whole code shakes" Shakes.swift 's/begin\(e, cell: cell, at: time\)/begin(e, at: time)/'
tried "an embedded screen is clicked where it is drawn" Screen.swift 's/drawn\.then\(\.translation\(-canvas\.aside\.x, -canvas\.aside\.y\)\)/drawn/'

git -C "$root" fetch --quiet --depth=1 https://github.com/TelegramMessenger/Loom.git "$BASE"
rm Sources/LoomDesktop/Shakes.swift
git -C "$root" checkout --quiet FETCH_HEAD -- Devkit/desktop/Sources
swift build --product LoomDesktop 2>&1 | tail -1
form before
rest before
for theme in Day Night; do
  cmp -s "$work/before-over-$theme.png" "$work/after-over-$theme.png" && echo "SAME after the motion, $theme" || echo "DIFF after the motion, $theme"
  cmp -s "$work/before-name-$theme.png" "$work/after-name-$theme.png" && echo "WRONG nothing moves, $theme" || echo "DIFF during the motion, $theme, expected"
done
same=0 different=0 unsteady=0
for picture in "$work"/before/*.png; do
  name=$(basename "$picture")
  if ! cmp -s "$work/after/$name" "$work/again/$name"; then unsteady=$((unsteady + 1))
  elif cmp -s "$picture" "$work/after/$name"; then same=$((same + 1))
  else different=$((different + 1)); echo "DIFF at rest $name"; fi
done
echo "REST same $same, different $different, not the same twice $unsteady"
ls -la "$OUT"
rm -r "$work"
