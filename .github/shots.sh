cat > voice.loom <<'L'
state peaks = [0.2, 0.2, 0.35, 0.6, 0.9, 1, 0.75, 0.5, 0.3, 0.2, 0.45, 0.8, 1, 0.95, 0.6, 0.4, 0.2, 0.2, 0.3, 0.55, 0.7, 0.85, 1, 0.8, 0.5, 0.35, 0.2, 0.4, 0.65, 0.9, 0.7, 0.45, 0.3, 0.2, 0.2, 0.5, 0.8, 0.6, 0.3, 0.2, 0.4, 0.7, 1, 0.9, 0.55, 0.3, 0.2, 0.2, 0.35, 0.6, 0.8, 0.5, 0.3]
VStack(spacing: 10, alignment: .leading) {
    Text("Voice message").font(size: 12).color(.secondary)
    ZStack(alignment: .topLeading) {
        Waveform(peaks, color: "secondary", bars: ["width": 2, "gap": 2, "min": 2, "max": 10, "radius": 1, "alignment": "bottom"]).frame(width: 160, height: 18)
        ZStack(alignment: .topLeading) {
            Waveform(peaks, color: "accent", bars: ["width": 2, "gap": 2, "min": 2, "max": 10, "radius": 1, "alignment": "bottom"]).frame(width: 160, height: 18)
        }.frame(width: 65, height: 18).clip()
    }.frame(width: 160, height: 18)
    Text("Trimming a recording").font(size: 12).color(.secondary)
    Waveform(peaks, from: 30, to: 130, progress: 80, color: "accent", outside: "secondary", played: "#ff3b30").frame(width: 160, height: 34)
    Text("Voice message to listen to once").font(size: 12).color(.secondary)
    Waveform(peaks, from: 0, to: 160, progress: 96, color: "clear", outside: "clear", played: "accent", bars: ["width": 2, "gap": 2, "min": 2, "max": 10, "radius": 1, "alignment": "bottom"]).frame(width: 160, height: 20)
}.padding(14).fillWidth().fillHeight().background(.background)
L
shoot() { mkdir -p "$OUT/$1"; for t in Day Night; do LoomDesktop voice.loom --size 220x190 --scale 2 --theme $t --shot "$OUT/$1/waveform-$t.png"; done; }
shoot after
python3 -I - Sources/LoomDesktop/Painter.swift <<'P'
import sys
s = open(sys.argv[1]).read()
new = "        c.waveform(e.style, palette, rect)\n"
old = '''        guard let peaks = e.style.peaks.asList, !peaks.isEmpty else { return }
        let count = max(1, min(peaks.count, Int(rect.width / 4)))
        let played = Double(Self.fraction(e)) * Double(count)
        let on = palette.ink(e.style.tint, "accent"), off = palette.ink(e.style.offTint, "track")
        for i in 0..<count {
            let peak = max(0, min(1, peaks[i * peaks.count / count].asDouble ?? 0))
            let height = max(2, CGFloat(peak) * rect.height)
            c.fill(CGRect(x: rect.minX + CGFloat(i) * 4, y: rect.maxY - height, width: 2, height: height), Radii(1), Double(i) < played ? on : off)
        }
'''
assert s.count(new) == 1
open(sys.argv[1], "w").write(s.replace(new, old))
P
swift build --product LoomDesktop
shoot before
swift test --filter WaveformShotTests > old.txt 2>&1 || true
echo "OLD DRAWING: $(grep -aE 'Executed [0-9]+ tests' old.txt | tail -1)"
grep -aoE "error: WaveformShotTests\.[A-Za-z]+" old.txt | sort -u | sed 's/error:/OLD DRAWING fails/' || true
python3 -I - Sources/LoomDesktop/Painter.swift <<'P'
import re, sys
s = open(sys.argv[1]).read()
a = s.index("        guard let peaks = e.style.peaks.asList"); b = s.index("    }\n\n", s.index("? on : off)", a) + 20)
open(sys.argv[1], "w").write(s[:a] + "        c.waveform(e.style, palette, rect)\n" + s[b:])
P
git diff --stat -- Sources
