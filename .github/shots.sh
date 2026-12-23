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
}.padding(20).onAppear { on = true }
LOOMDOC
cat > /tmp/fallback-paths.loom <<'LOOMDOC'
component Ring(text) {
    Text(text).font(size: 15, weight: "semibold").frame(width: 150, height: 150).alongPath(rect: [18, 18, 114, 114], radius: 57, offset: 0, anchor: "center")
}
HStack(spacing: 16) {
    Ring(text: "Emoji 👋 👩‍👩‍👧 🇺🇦 👍🏽 and text")
    Ring(text: "漢字とかな 한국어 中文 text")
    Ring(text: "हिन्दी ไทย Ελληνικά abc")
}.padding(16)
LOOMDOC
for theme in Day Night; do
  LoomDesktop /tmp/late-copies.loom --theme $theme --size 380,230 --scale 2 --wait 0.7 --verbose --shot "$OUT/late-copies-$theme.png"
  LoomDesktop /tmp/fallback-paths.loom --theme $theme --size 520,182 --scale 2 --wait 0.3 --verbose --shot "$OUT/fallback-paths-$theme.png"
done
