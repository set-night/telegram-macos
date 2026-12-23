cat > ripple.loom <<'L'
VStack(spacing: 14) {
    VStack(spacing: 0) {
        for row in ["Notifications", "Privacy", "Devices"] key row {
            Text(row).padding(14).fillWidth().hoverColor(.highlight).ripple("#8080804D").onTap {}
        }
    }.background(.card).cornerRadius(14).clip()
    HStack(spacing: 14) {
        Text("Send").color("#FFFFFF").padding(12).frame(width: 130).background(.accent).cornerRadius(20).ripple("#FFFFFF60").onTap {}
        Text("Cancel").padding(12).frame(width: 130).background(.card).cornerRadius(20).ripple("#8080804D").onTap {}
    }
}.padding(16).fillWidth().fillHeight().background(.groupedBackground)
L
for t in Day Night; do
  s="LoomDesktop ripple.loom --size 320x230 --scale 2 --theme $t"
  for w in 0.03 0.08 1; do
    $s --mouse-down 60,30 --wait $w --shot "$OUT/row-$w-$t.png"
    $s --mouse-down 50,185 --wait $w --shot "$OUT/button-$w-$t.png"
  done
  $s --mouse-down 50,185 --wait 0.3 --mouse-up 50,185 --wait 0.1 --shot "$OUT/fade-$t.png"
done
