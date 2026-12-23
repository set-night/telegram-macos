set -e
cat > /tmp/bars.loom <<'L'
VStack(spacing: 14, alignment: .leading) {
    Text("Buffered range").font(size: 13)
    Slider(0.35, min: 0, max: 1, lineWidth: 5).linear(["align": "center", "round": true, "fetchingColor": "text@0.35", "ranges": [[0.2, 0.75]]]).tint("accent").background("text@0.12").frame(width: 320, height: 12)
    Text("Fetching and preview").font(size: 13)
    Slider(0.25, min: 0, max: 1, lineWidth: 8).linear(["align": "center", "round": true, "fetching": 0.8, "fetchingColor": "text@0.2", "preview": 0.55, "previewColor": "accent@0.4"]).tint("accent").background("text@0.08").frame(width: 320, height: 12)
    Text("Playback, ten seconds after 0:20 of 1:00").font(size: 13)
    Slider(0, min: 0, max: 1, lineWidth: 4).linear(["align": "center", "round": true]).playback(["duration": 60, "offset": 20]).tint("accent").background("text@0.12").frame(width: 320, height: 12)
    Text("Minimum width at zero").font(size: 13)
    Slider(0, min: 0, max: 1, lineWidth: 8).linear(["align": "center", "round": true, "minimum": true]).tint("accent").background("text@0.12").frame(width: 320, height: 12)
}.padding(20)
L
for theme in Day Night; do
  LoomDesktop /tmp/bars.loom --theme $theme --size 360x260 --scale 2 --hover 5,5 --wait 10 --shot "$OUT/$theme.png"
done
