set -eu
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
