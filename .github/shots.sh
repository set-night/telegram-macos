cat > l.loom <<"LOOM"
VStack(alignment: .leading, spacing: 10) {
    for s in [11, 12, 13, 14, 15, 17, 20, 26] {
        Text("ÅÉ Hg \(s) one\nÅÉ Hg \(s) two").font(size: s).background("accent@0.3")
    }
}.padding(20).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop l.loom --size 260x560 --scale 2 --theme $t --shot $OUT/line-$t.png; done
