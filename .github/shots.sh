cat > g.loom <<'L'
state on = true
state step = 1
state tab = 0
VStack(spacing: 16, alignment: .leading) {
    Toggle(isOn: $on)
    StepSlider(value: step, steps: ["S", "M", "L"]).frame(width: 200).onChange { step = newValue }
    Segments(titles: ["One", "Two", "Three"], binding: $tab, glassSize: "xl")
    Text("Done").padding(h: 20, v: 10).glass(radius: 999, interactive: true).onTap { }
}.padding(24).fillWidth().fillHeight()
L
for n in 1 2 3 4; do
  k=""; for i in $(seq $n); do k="$k --key tab"; done
  LoomDesktop g.loom --size 360x280 --scale 2 --theme Day $k --shot "$OUT/focus$n.png"
done
