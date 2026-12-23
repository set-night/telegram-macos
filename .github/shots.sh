cat > card.loom <<"LOOM"
let w = 370
let h = 232
component Parallax(amount) {
    ZStack(alignment: .topLeading) { content }.fillWidth().fillHeight()
        .pointerTransform(reference: "card", parallaxX: amount, parallaxY: amount, returnSpring: 0)
}
component Gloss() {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#FFFFFF00", "#FFFFFF00", "#FFFFFF66", "#FFFFFF00", "#FFFFFF00"], stops: [0, 1.14 / 3, 1.28 / 3, 1.42 / 3, 1], start: [0, 0], end: [1, 1])
            .frame(width: 240, height: 240).offset(x: -80, y: -80)
            .pointerTransform(reference: "card", parallaxX: 60, parallaxY: 36, returnSpring: 0)
    }.frame(width: 80, height: 80, alignment: .topLeading).clip()
}
component Face() {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#1d4f91", "#2a9ef1"], angle: 45).cornerRadius(22).fillWidth().fillHeight()
        Rect().fillWidth().frame(height: 8).margin(top: 60).pointerTransform(reference: "card", raw: true, returnSpring: 0, colors: ["#ff5e5e", "#ffcd6a", "#a0de7e", "#53edd6", "#82b1ff"], colorAxis: 0)
        Rect().fill("#ffffff30").frame(width: 80, height: 80).cornerRadius(16).margin(leading: 250, top: 110)
        ZStack { Gloss() }.margin(leading: 250, top: 110)
        Parallax(amount: 4) { Text("1 024.50 Grams").font(size: 26, weight: "bold").color("#ffffff").margin(leading: 20, top: 90) }
        Parallax(amount: 6) { Text("UQAx 7f3K Lm92 PqRs").font(size: 13).color("#ffffffcc").margin(leading: 20, top: 190) }
        Rect().fill("#ffffff").frame(width: 28, height: 28).cornerRadius(6).margin(leading: 320, top: 18).pointerTransform(reference: "card", rotate: 60, raw: true, returnSpring: 0)
    }.frame(width: w, height: h).cornerRadius(22).clip()
}
ZStack {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#0d2b52", "#16508a"]).cornerRadius(22).frame(width: w, height: h)
            .pointerTransform(reference: "card", pitch: 6.5, yaw: 6.5, perspective: 800, origin: [0, 0], fit: true, thickness: 9, shift: true, shiftOpacity: 0.35, returnSpring: 0)
        Face().pointerTransform(reference: "card", pitch: 6.5, yaw: 6.5, perspective: 800, origin: [0, 0], fit: true, thickness: 9, returnSpring: 0)
    }.frame(width: w, height: h).id("card")
}.fillWidth().fillHeight()
LOOM
waits=$(for i in $(seq 30); do printf -- '--wait 0.1 '; done)
for theme in Day Night; do
  LoomDesktop card.loom --size 430x292 --theme $theme --shot $OUT/rest-$theme.png
  for at in right:395,146 corner:390,250 left:40,40; do
    LoomDesktop card.loom --size 430x292 --theme $theme --hover ${at#*:} $waits --shot $OUT/${at%%:*}-$theme.png
    [ $theme = Day ] && TILT=affine LoomDesktop card.loom --size 430x292 --theme $theme --hover ${at#*:} $waits --shot $OUT/affine-${at%%:*}-$theme.png
  done
done
true
