cat > focus.loom <<'L'
state on = true
state volume = 40
VStack(spacing: 16, alignment: .leading) {
    Text("Notifications").font(size: 20, weight: 700)
    HStack { Text("Show previews"); Spacer(); Toggle(isOn: $on) }.fillWidth()
    Slider(value: $volume, min: 0, max: 100).fillWidth()
    Button("Save") { }
}.padding(24).fillWidth().fillHeight()
L
for t in Day Night; do
  LoomDesktop focus.loom --size 360x220 --scale 2 --theme $t --key tab --shot "$OUT/toggle-$t.png"
  LoomDesktop focus.loom --size 360x220 --scale 2 --theme $t --key tab --key tab --key tab --shot "$OUT/button-$t.png"
done
