cat > masks.loom <<'L'
component Sample(name) {
    VStack(spacing: 8, alignment: .center) { ZStack { content }.frame(width: 90, height: 70); Text(name).font(size: 11).color(.secondary) }.frame(width: 104)
}
component Box() { Rect().gradient(colors: ["#34C76F", "#3DA1FD"], angle: 90).frame(width: 90, height: 64) }
HStack(spacing: 0) {
    Sample(name: "circle") { Box().mask("circle") }
    Sample(name: "capsule") { Box().mask("capsule") }
    Sample(name: "rounded box") { Box().mask { Rect().fill(.white).cornerRadius(16).fillWidth().fillHeight() } }
    Sample(name: "path") { Box().mask(path: "M45 4 L86 60 L4 60 Z") }
    Sample(name: "path, stroke") { Box().mask(path: "M8 32 C30 -10 60 74 82 32", stroke: 8, cap: "round") }
    Sample(name: "circle, content") { ZStack { Box(); Rect().fill("#FF9500").frame(width: 90, height: 24) }.mask("circle") }
}.padding(14).background(.background)
L
for t in Day Night; do LoomDesktop masks.loom --size 660x130 --scale 2 --theme $t --shot "$OUT/masks-$t.png"; done
