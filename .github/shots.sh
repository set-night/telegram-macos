cat > l.loom <<"LOOM"
VStack(alignment: .leading, spacing: 10) {
    HStack(alignment: .top, spacing: 8) { for s in [11, 12, 13, 14, 15, 17, 26] { Text("Ågj\nÉqy\nHgp").font(size: s).background("accent@0.25") } }
    HStack(spacing: 10) {
        Circle().fill(.accent).frame(width: 50, height: 50)
        VStack(alignment: .leading, spacing: 0) {
            Text("Anna Berg").font(size: 13, weight: "semibold")
            Text("The new release is ready. I will send you the build this evening, please try the search.").color(.secondary).lineLimit(2)
        }.fillWidth()
    }.padding(10).background(.card).cornerRadius(10).frame(width: 340)
    Text("A longer message at 15 points. It wraps to several lines, so the height of a line adds up and moves everything that stands below it.").font(size: 15).frame(width: 340)
    Rect().fill(.accent).frame(width: 340, height: 2)
}.padding(14).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop l.loom --size 420x340 --theme $t --shot $OUT/l-$t.png; done
