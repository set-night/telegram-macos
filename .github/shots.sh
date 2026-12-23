cat > dim.loom <<'L'
state on = true
state level = 0.6
state name = "Anna"
VStack(spacing: 12) {
    HStack(spacing: 10) { Text("Saved Messages") }.padding(12).fillWidth().background(.card).hoverColor(.highlight).cornerRadius(10).onTap {}
    Button { Text("Done").color("#FFFFFF") }.padding(12).fillWidth().background(.accent).pressColor("#1B6FB5").cornerRadius(10).onTap {}
    HStack { Text("Notifications"); Spacer(); Toggle(isOn: $on) }.fillWidth()
    Slider(value: $level).fillWidth().frame(height: 20)
    TextField("Name", text: $name).fillWidth().frame(height: 32)
}.padding(16).fillWidth().fillHeight().background(.background)
L
cat > tint.loom <<'L'
VStack(spacing: 12) {
    Button { Text("Tint on press").pressTint("#E0453A") }.padding(12).fillWidth().background(.card).pressOpacity(1).cornerRadius(10).onTap {}
    Button { Text("Tint on hover").hoverTint("#E0453A") }.padding(12).fillWidth().background(.card).pressOpacity(1).cornerRadius(10).onTap {}
}.padding(16).fillWidth().fillHeight().background(.background)
L
cat > nest.loom <<'L'
VStack(spacing: 12) {
    HStack { Text("Row with a button"); Spacer(); Text("Close").padding(8).hoverColor("#E0453A60").cornerRadius(8).onTap {} }
        .padding(8).fillWidth().background(.card).hoverColor("#8080804D").cornerRadius(10).onTap {}
    ZStack {
        HStack { Text("Row below a badge") }.padding(14).fillWidth().background(.card).hoverColor("#8080804D").cornerRadius(10).onTap {}
        HStack { Spacer(); Text("NEW").font(size: 11).padding(6) }.fillWidth()
    }
}.padding(16).fillWidth().fillHeight().background(.background)
L
for t in Day Night; do
  n="LoomDesktop tint.loom --size 300x130 --theme $t"
  $n --mouse-down 60,36 --wait 1 --shot "$OUT/tint-press-$t.png"
  $n --hover 60,90 --wait 1 --shot "$OUT/tint-hover-$t.png"
  n="LoomDesktop nest.loom --size 300x130 --theme $t"
  $n --hover 255,36 --wait 1 --shot "$OUT/nest-$t.png"
  $n --hover 150,92 --wait 1 --shot "$OUT/covered-$t.png"
done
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
