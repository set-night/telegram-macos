cat > bar.loom <<'L'
ScrollView {
    VStack(spacing: 0) {
        for row in range(40) key row {
            VStack(spacing: 0) { Text("Chat \(row + 1)").padding(12).fillWidth(); Divider() }.hoverColor(.highlight).onTap { emit("open", row) }
        }
    }
}.fillWidth().fillHeight().background(.background)
L
for t in Day Night; do
  s="LoomDesktop bar.loom --size 300x260 --theme $t"
  $s --hover 294,60 --wait 5 --shot "$OUT/hover-$t.png"
  $s --select 295,10,295,130,1 --hover 294,130 --wait 5 --shot "$OUT/drag-$t.png"
  $s --click 295,250 --hover 294,200 --wait 5 --shot "$OUT/page-$t.png"
done
