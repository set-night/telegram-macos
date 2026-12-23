cat > p.loom <<'L'
state progress = 0.4
HStack(spacing: 24) {
    InfiniteProgress(nil).frame(width: 48, height: 48)
    InfiniteProgress(nil, lineWidth: 1.5).frame(width: 24, height: 24)
    InfiniteProgress(0.4).frame(width: 48, height: 48)
}.padding(24).fillWidth().fillHeight()
L
for t in Day Night; do LoomDesktop p.loom --size 260x100 --scale 2 --theme $t --wait 0.9 --shot "$OUT/progress-$t.png" || LoomDesktop p.loom --size 260x100 --scale 2 --theme $t --shot "$OUT/progress-$t.png"; done
