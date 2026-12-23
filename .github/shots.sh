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
shoot() { for theme in Day Night; do
  LoomDesktop /tmp/bars.loom --theme $theme --size 360x260 --scale 2 --hover 5,5 --wait 10 --shot "$OUT/$1-$theme.png"
done; }

shoot after
cat > /tmp/mutate.py <<'P'
import sys
S='Sources/LoomDesktop/'
M={
 'before':(S+'Painter.swift','        case .slider where SeekBar.isLinear(e): linear(e, look, c, bounds, visible)\n',''),
 'clock':(S+'Screen.swift','        painter.media = clock.media\n',''),
 'offscreen':(S+'LinearBar.swift','if visible { wait =','do { wait ='),
 'pointer':(S+'Screen.swift','if SeekBar.isLinear(e) {\n            fraction','if e.kind == .chart {\n            fraction'),
 'padding':(S+'SeekBar.swift','        geometry.insets = e.style.padding\n',''),
 'kept':(S+'Painter.swift','        made.linear = (kept as? Look)?.linear\n',''),
 'seek':('../../Sources/LoomCore/LinearProgress.swift','seek == b.seek && ',''),
}
f,a,b=M[sys.argv[1]]; s=open(f).read(); assert s.count(a)==1,(sys.argv[1],s.count(a)); open(f+'.keep','w').write(s); open(f,'w').write(s.replace(a,b)); print(f)
P
restore() { mv "$f.keep" "$f"; sleep 1; touch "$f"; }
f=$(python3 -I /tmp/mutate.py before); swift build --product LoomDesktop | tail -1; shoot before; restore
swift test --filter 'LinearBarTests|ScrubTests' > /tmp/clean.log 2>&1 && echo "CLEAN: passed without a break" || { echo "CLEAN FAILED"; grep -E "error:" /tmp/clean.log | head; }
for m in clock offscreen pointer padding kept seek; do
  f=$(python3 -I /tmp/mutate.py $m)
  if swift test --filter 'LinearBarTests|ScrubTests' > /tmp/$m.log 2>&1; then echo "SURVIVED: $m"; elif grep -q 'Executed .* tests' /tmp/$m.log; then echo "CAUGHT: $m $(grep -oE "'[A-Za-z]+\.test[A-Za-z]+' failed" /tmp/$m.log | sort -u | tr '\n' ' ')"; else echo "NOT RUN: $m"; tail -5 /tmp/$m.log; fi
  restore
done
