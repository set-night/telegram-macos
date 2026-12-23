set -eu
cat > /tmp/late-copies.loom <<'LOOMDOC'
state on = false
component Wave(name) {
    VStack(spacing: 10, alignment: .leading) {
        content
        Text(name).font(size: 12).color(.secondary)
    }
}
component Bar() {
    Rect().fill(on ? "#ff9500" : "#3478f6").cornerRadius(5).frame(width: 14, height: on ? 60 : 16).margin(top: on ? 0 : 44).animation(duration: 0.8, curve: "linear")
}
VStack(spacing: 20, alignment: .leading) {
    Wave(name: "without delay") { ZStack(alignment: .topLeading) { Bar() }.frame(width: 14, height: 60).replicate(count: 14, x: 22) }.frame(width: 320)
    Wave(name: "delay: 0.06") { ZStack(alignment: .topLeading) { Bar() }.frame(width: 14, height: 60).replicate(count: 14, x: 22, delay: 0.06) }.frame(width: 320)
}.padding(20).onTap { on = true }
LOOMDOC
cat > /tmp/loading-ring.loom <<'LOOMDOC'
component Ring(size) {
    let r = size / 2 - 2
    Rect().gradient(colors: ["#34c759", "#007aff"], angle: 90).frame(width: size, height: size)
        .mask {
            ZStack(alignment: .topLeading) {
                Path("M\(size / 2) 2 A\(r) \(r) 0 0 1 \(size / 2 + r * 0.2) \(2 + r * 0.02)").contentMode("original").border("#FFFFFFFF", 3).lineCap("round").frame(width: size, height: size)
                    .keyframes(strokeStart: [0, 1, 1, 0], times: [0, 0.45, 0.55, 1], duration: 2.5, repeat: true, curve: "linear")
            }
                .frame(width: size, height: size)
                .replicate(count: 30, rotation: 12, delay: 0.025)
        }
}
Ring(size: 120).padding(20)
LOOMDOC
for theme in Day Night; do
  LoomDesktop /tmp/late-copies.loom --theme $theme --size 380,230 --scale 2 --click 100,60 --wait 0.5 --verbose --shot "$OUT/late-copies-$theme.png"
  LoomDesktop /tmp/loading-ring.loom --theme $theme --size 160,160 --scale 2 --wait 0.7 --verbose --shot "$OUT/loading-ring-$theme.png"
done

cat > /tmp/fallback-paths.loom <<'LOOMDOC'
component Ring(text) {
    VStack(spacing: 10) {
        Text(text).font(size: 15, weight: "semibold").frame(width: 150, height: 150).alongPath(rect: [18, 18, 114, 114], radius: 57, offset: 0, anchor: "center")
        Text(text).font(size: 11).lineLimit(1)
    }
}
HStack(spacing: 16) {
    Ring(text: "Emoji 👋 👩‍👩‍👧 🇺🇦 👍🏽 and text")
    Ring(text: "Latin שלום עולם Ελληνικά")
    Ring(text: "Русский سلام بالعالم → ♥ ∑")
}.padding(16)
LOOMDOC
for theme in Day Night; do
  LoomDesktop /tmp/fallback-paths.loom --theme $theme --size 520,216 --scale 2 --wait 0.3 --verbose --shot "$OUT/fallback-paths-$theme.png"
done
