cat > /tmp/t.loom <<'L'
state sound = true
state preview = true
state badge = false
let rows = [["Sound", 0], ["Message preview", 1], ["Badge", 2]]
VStack(spacing: 0) {
    HStack { Text("Sound").font(size: 14); Spacer(); Toggle(isOn: $sound) }.padding(horizontal: 16).frame(height: 44)
    Divider()
    HStack { Text("Message preview").font(size: 14); Spacer(); Toggle(isOn: $preview) }.padding(horizontal: 16).frame(height: 44)
    Divider()
    HStack { Text("Badge").font(size: 14); Spacer(); Toggle(isOn: $badge) }.padding(horizontal: 16).frame(height: 44)
}.fillWidth().fillHeight().background(.background)
L
sed -i '/^let rows/d' /tmp/t.loom
for t in Day Night; do
LoomDesktop /tmp/t.loom --size 300x136 --theme $t --select 268,22,282,22,1 --select 255,112,282,112,1 --shot $OUT/toggle-$t.png
done
