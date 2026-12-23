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
cat > copy.loom <<'L'
VStack(spacing: 14, alignment: .leading) {
    Text("Terms").font(size: 20, weight: 700)
    Text("Read the terms before you buy a gift.").selectable()
    Text("Details are in [our full terms](https://example.com/terms).").markdown().selectable().onLink { }
}.padding(24).fillWidth().fillHeight()
L
for t in Day Night; do
  LoomDesktop copy.loom --size 360x200 --scale 2 --theme $t --select 94,106,94,106,2 --menu 94,106 --shot "$OUT/copy-$t.png"
  LoomDesktop copy.loom --size 360x200 --scale 2 --theme $t --menu 142,137 --shot "$OUT/link-$t.png"
done
mkdir -p libs && : > libs/prelude.loom
cat > libs/TelegramLibraries.json <<'J'
[{"name": "ui", "summary": "Host", "functions": [{"name": "menu", "summary": "Menu", "kind": "action", "access": "user", "parameters": ["event", "items", "hoverEvent", "options"], "parameterTypes": ["string", "[any]", "string", "record"], "optional": 2}]}]
J
cat > menu.loom <<'L'
import ui
on picked(id) { emit("picked", id) }
VStack(spacing: 14, alignment: .leading) {
    Text("Saved Messages").font(size: 20, weight: 700)
    Text("Right click for the menu").color(.secondary)
}.padding(24).fillWidth().fillHeight().onMenu {
    ui.menu("picked", ["Reply", ["title": "Copy", "id": "copy", "key": "⌘C"], ["title": "Pin", "id": "pin", "enabled": false], ["title": "Notifications", "id": "on", "checked": true], ["title": "Mute", "id": "mute", "items": [["title": "For 1 Hour", "id": 1], ["title": "For 1 Day", "id": 24], ["title": "Forever", "id": 0]]], ["separator": true], ["title": "Delete", "id": "delete", "destructive": true]])
}
L
for t in Day Night; do
  LoomDesktop menu.loom --prelude libs/prelude.loom --size 420x300 --scale 2 --theme $t --menu 40,60 --shot "$OUT/menu-$t.png"
  LoomDesktop menu.loom --prelude libs/prelude.loom --size 420x300 --scale 2 --theme $t --menu 40,60 --key up --key up --key right --shot "$OUT/submenu-$t.png"
done
