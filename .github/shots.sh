set -o pipefail
cat > m.loom <<"LOOM"
state on = false
component Line(old, new) { Text(on ? new : old).font(size: 22, weight: "semibold").contentTransition("textMorph").animation(duration: 3, curve: "linear") }
VStack(alignment: .leading, spacing: 14) {
    Line(old: "Follow", new: "Following you")
    Line(old: "3 photos", new: "14 photos selected")
    Line(old: "👍 bananas", new: "a banana 👍")
    Line(old: "שלום", new: "שלום עולם")
    Line(old: "مرحبا", new: "مرحبا بكم")
    Text("Change").id("go").onTap { on = true }
}.padding(20).fillWidth().fillHeight()
LOOM
draw() { for t in Day Night; do for w in 0.05 1.5 3.4; do LoomDesktop m.loom --size 320x280 --scale 2 --theme $t --tap go --wait $w --shot $OUT/$1-$t-$w.png; done; done; }
draw after
f=Sources/LoomDesktop/ShownContent.swift
perl -pi -e 's/s\.contentTransition == "textMorph"/s.contentTransition == "never"/' $f
swift build --product LoomDesktop 2>&1 | tail -3; draw before
swift test --filter TextMorphTests 2>&1 | grep -E "error:|Test Case .*(passed|failed)|Executed" | cut -c1-240 > $OUT/without.txt
git checkout -q -- $f; tail -5 $OUT/without.txt; true
