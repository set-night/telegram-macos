set -e
cat > cuts.loom <<'L'
component Sticker() {
    ZStack {
        Rect().pathData("M40 4 L51 29 L78 31 L57 49 L64 76 L40 61 L16 76 L23 49 L2 31 L29 29 Z").fill("#FF9500").frame(width: 80, height: 80)
        Circle().fill("#5856D6").frame(width: 22, height: 22).offset(x: 0, y: 4)
    }.frame(width: 80, height: 80)
}
component Sample(name) {
    VStack(spacing: 8, alignment: .center) { ZStack { content }.frame(width: 112, height: 112); Text(name).font(size: 11).color(.secondary) }.frame(width: 124)
}
component Card() { Rect().gradient(colors: ["#34C76F", "#3DA1FD"], angle: 90).cornerRadius(14).frame(width: 112, height: 112) }
VStack(spacing: 10, alignment: .leading) {
    HStack(spacing: 0) {
        Sample(name: "artwork") { Card(); Sticker() }
        Sample(name: "wallet card cut") { Card(); Sticker().alphaMorphology(radius: 5, blur: 0.6, threshold: 0.8, softness: 0.4, color: "#FFFFFF"); Sticker() }
        Sample(name: "sticker base") { Card(); Sticker().alphaMorphology(radius: 5, blur: 0.5, threshold: 0.8, softness: 0.05, color: "#FFFFFF").rotation(18); Sticker().rotation(18) }
        Sample(name: "text knockout") { Card(); ZStack { Text("12.5").font(size: 34, weight: "bold") }.frame(width: 90, height: 60).alphaMorphology(radius: 3.5, blur: 2.2, invert: true, color: "#000000") }
    }
    HStack(spacing: 0) {
        Sample(name: "shrunk, accent") { Sticker().alphaMorphology(radius: -3, color: "accent") }
        Sample(name: "blur, text color") { Sticker().alphaMorphology(blur: 4, color: "text") }
        Sample(name: "threshold 0.5") { Sticker().alphaMorphology(radius: 4, blur: 3, threshold: 0.5, softness: 0.05, color: "text") }
        Sample(name: "opacity 0.4") { Sticker().alphaMorphology(radius: 4, color: "accent").opacity(0.4) }
    }
}.padding(14).background(.background)
L
shoot() { for t in Day Night; do LoomDesktop cuts.loom --size 524x312 --scale 2 --theme $t --shot "$OUT/cuts-$1-$t.png"; done; }
shoot after
cat > change.py <<'P'
import sys
P='Sources/LoomDesktop/Painter.swift'; S='Sources/LoomDesktop/Silhouette.swift'
M={
 'call':(P,'        let silhouette = Silhouette(e, bounds.size, &c, palette, trust)\n        defer { silhouette?.finish() }\n',''),
 'opacity':(S,'        canvas.alpha = 1\n',''),
 'limit':(S,'trust: trust','trust: .app'),
 'scale':(S,'Float(Double(plan.radius) * t.magnitude)','Float(plan.radius)'),
 'threshold':(S,'plan.threshold?.bias ?? 0','0'),
 'color':(S,'value.fields?["color"].flatMap { ColorRef($0) }','nil'),
}
f,a,b=M[sys.argv[1]]; s=open(f).read(); assert s.count(a)==1,(sys.argv[1],s.count(a)); open(f+'.keep','w').write(s); open(f,'w').write(s.replace(a,b)); print(f)
P
f=$(python3 -I change.py call); swift build --product LoomDesktop | tail -1; shoot before; mv "$f.keep" "$f"
for m in call opacity limit scale threshold color; do
  f=$(python3 -I change.py $m)
  if swift test --filter SilhouetteTests > $m.log 2>&1; then echo "SURVIVED: $m"; elif grep -q 'Executed .* tests' $m.log; then echo "CAUGHT: $m $(grep -oE "[A-Za-z]+\.test[A-Za-z]+' failed" $m.log | sort -u | tr '\n' ' ')"; else echo "NOT RUN: $m"; tail -5 $m.log; fi
  mv "$f.keep" "$f"
done
