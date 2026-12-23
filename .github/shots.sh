cat > /tmp/t.loom <<'L'
state sound = true
state preview = true
state badge = false
VStack(spacing: 0) {
    HStack { Text("Sound").font(size: 14); Spacer(); Toggle(isOn: $sound) }.padding(horizontal: 16).frame(height: 44)
    Divider()
    HStack { Text("Preview, clickable row").font(size: 14); Spacer(); Toggle(value: preview) }.padding(horizontal: 16).frame(height: 44).onTap { preview = !preview }
    Divider()
    HStack { Text("Badge").font(size: 14); Spacer(); Toggle(isOn: $badge) }.padding(horizontal: 16).frame(height: 44)
}.fillWidth().fillHeight().background(.background)
L
for g in gpui flat; do for t in Day Night; do
LoomDesktop /tmp/t.loom --size 300x136 --theme $t --glass $g --verbose --select 268,22,282,22,1 --select 268,67,282,67,1 --select 255,112,282,112,1 --wait 3 --shot $OUT/toggle-$g-$t.png
done; done
