cat > p.loom <<'L'
state progress = 0.4
HStack(spacing: 24) {
    InfiniteProgress(nil).frame(width: 48, height: 48)
    InfiniteProgress(nil, lineWidth: 1.5).frame(width: 24, height: 24)
    InfiniteProgress(0.4).frame(width: 48, height: 48)
}.padding(24).fillWidth().fillHeight()
L
for t in Day Night; do LoomDesktop p.loom --size 260x100 --scale 2 --theme $t --wait 0.9 --shot "$OUT/progress-$t.png" || LoomDesktop p.loom --size 260x100 --scale 2 --theme $t --shot "$OUT/progress-$t.png"; done
cat > c.loom <<'L'
HStack(spacing: 24) {
    Rect().frame(width: 100, height: 60).background(.accent).cornerRadius(topLeading: 50, curve: "path")
    Rect().frame(width: 100, height: 60).background(.accent).cornerRadius(topLeading: 40, bottomLeading: 80, curve: "path")
    Rect().frame(width: 100, height: 60).background(.accent).cornerRadius(topLeading: 50)
}.padding(24).fillWidth().fillHeight()
L
for t in Day Night; do LoomDesktop c.loom --size 400x110 --scale 2 --theme $t --shot "$OUT/corners-$t.png"; done
