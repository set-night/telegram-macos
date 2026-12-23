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
