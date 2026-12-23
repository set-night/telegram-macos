set -e
cat > /tmp/blur.loom <<'L'
state open = false
state names = ["Anna", "Boris", "Clara", "Daniel", "Emma"]
state notes = ["See you at the station", "The photos are ready", "Call me after lunch", "Two tickets for Friday", "Thank you"]
ZStack {
    VStack(spacing: 0) {
        for name, i in names key name {
            HStack(spacing: 12) {
                Circle().fill(i % 2 == 0 ? "accent" : "#e8833a").frame(width: 40, height: 40)
                VStack(spacing: 3, alignment: .leading) { Text(name).font(size: 15); Text(notes[i]).font(size: 13).color(.secondary) }
                Spacer()
            }.padding(h: 14).frame(height: 56)
        }
    }.fillWidth().fillHeight().blur(open ? 14 : 0).animation(duration: 0.4, curve: "linear")
}.fillWidth().fillHeight().background(.background).onTap { open = !open }
L
sed 's/blur(open ? 14 : 0).animation([^)]*)/blur(14)/' /tmp/blur.loom > /tmp/still.loom
sed 's/Thank you/Thank you 🙂/' /tmp/still.loom > /tmp/emoji.loom
sed 's/.blur(14)//' /tmp/emoji.loom > /tmp/emoji-sharp.loom
grep -q 'blur(14)$' /tmp/still.loom
fc-list | grep -i emoji || echo "NO EMOJI FONT"
shoot() { for theme in Day Night; do
  for at in 0 0.1 0.2 0.3 0.5; do
    wait=(); [ $at = 0 ] || wait=(--wait $at)
    LoomDesktop /tmp/blur.loom --theme $theme --size 300x280 --scale 2 --click 150,140 "${wait[@]}" --shot "$OUT/$1-$at-$theme.png"
  done
  LoomDesktop /tmp/blur.loom --theme $theme --size 300x280 --scale 2 --shot "$OUT/$1-rest-$theme.png"
  for s in still emoji emoji-sharp; do LoomDesktop /tmp/$s.loom --theme $theme --size 300x280 --scale 2 --shot "$OUT/$1-$s-$theme.png"; done
done
steps=(); for i in $(seq 24); do steps+=(--wait 0.0166); done
from=$(date +%s%N); LoomDesktop /tmp/blur.loom --size 1200x800 --scale 2 --click 150,140 "${steps[@]}" --shot /tmp/time.png; echo "TIME $1 $(( ($(date +%s%N) - from) / 1000000 )) ms for 24 steps"; }
same() { if cmp -s "$OUT/$1" "$OUT/$2"; then echo "SAME $1 $2"; else echo "DIFF $1 $2"; fi; }
shoot after
f=Sources/LoomDesktop/Animations.swift; cp $f /tmp/keep.swift
cut() { python3 -I - "$1" "$2" <<'P'
import sys
f='Sources/LoomDesktop/Animations.swift'; s=open(f).read(); assert s.count(sys.argv[1])==1, sys.argv[1]; open(f,'w').write(s.replace(sys.argv[1],sys.argv[2]))
P
}
cut '        if motion.blur.running { out.blur = min(200, max(0, blur)) }
' ''
cut ' || blur.running' ''
swift build --product LoomDesktop | tail -1
shoot before
mutant() { if swift test --filter BlurAnimationTests > /tmp/$1.log 2>&1; then echo "SURVIVED: $1"; elif grep -q 'Executed .* tests' /tmp/$1.log; then echo "CAUGHT: $1 $(grep -oE "\.test[A-Za-z]+' failed|\.test[A-Za-z]+'? : error" /tmp/$1.log | sort -u | tr '\n' ' ')"; else echo "NOT RUN: $1"; tail -5 /tmp/$1.log; fi; cp /tmp/keep.swift $f; }
mutant main
cut ' || blur.running' ''; mutant frames
cut 'motion.blur.aim(Look.blur(e), curve' 'motion.blur.aim(Look.blur(e), recolor'; mutant color
cut 'out.blur = min(200, max(0, blur))' 'out.blur = Look.blur(e)'; mutant jump
for t in Day Night; do
  for s in rest still emoji emoji-sharp 0.5; do same before-$s-$t.png after-$s-$t.png; done
  for s in 0 0.1 0.2 0.3; do same before-$s-$t.png after-$s-$t.png; done
  same before-0-$t.png before-0.5-$t.png; same after-0-$t.png after-rest-$t.png; same after-0.5-$t.png after-still-$t.png; same after-emoji-$t.png after-emoji-sharp-$t.png
done
