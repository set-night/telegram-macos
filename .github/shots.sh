cat > f.loom <<"LOOM"
let size = [370, 232]
let s = 1
state folded = 0
func pitch(f) = 3.141592653589793 / 3 * f * (2 - f)
func scaleOf(f) = 1 + (0.19 - 1) * f
func depth(f) = -f / 650
func of(k, sn, cn, d, a, b) = [k, 0, 0, 0, k * sn * a, k * cn + k * sn * b, k * sn, k * sn * d, cn * a, -sn + cn * b, cn, cn * d, 0, 0, 0, 1]
func fold(f) = of(scaleOf(f), sin(pitch(f)), cos(pitch(f)), depth(f), -depth(f) * size[0] / 2, -depth(f) * size[1] / 2)
component Card(f) {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#1d4f91", "#2a9ef1"], angle: 45).fillWidth().fillHeight()
        Text("1 024.50 Grams").font(size: 26, weight: "bold").color("#ffffff").margin(leading: 20, top: 90)
        Text("UQAx 7f3K Lm92 PqRs").font(size: 13).color("#ffffffcc").margin(leading: 20, top: 190)
    }.frame(width: size[0], height: size[1]).cornerRadius(22).clip().transform(matrix: fold(f))
}
component Bubble(m) {
    ZStack { Rect().gradient(colors: ["#ff9a5e", "#ff516a"], angle: 90).fillWidth().fillHeight() }.frame(width: 64, height: 64).cornerRadius(32).clip().transform(matrix: m)
}
VStack(spacing: 10) {
    HStack(spacing: 10) { Card(f: 0) Card(f: 0.3) }
    HStack(spacing: 10) { Card(f: 0.6) Card(f: 1) }
    HStack(spacing: 40) {
        Bubble(m: [1, 0, 0, 1, 0, 0]) Bubble(m: [1.25, 0, 0, 0.9, 0, 0]) Bubble(m: [1.08, 0.17, 0.17, 1.08, 0, 0])
        Rect().fill("accent").frame(width: 64, height: 64).cornerRadius(12).transform(matrix: [0.87, 0.5, -0.5, 0.87, 0, 0])
    }.frame(height: 90)
}.padding(16).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop f.loom --size 790x620 --theme $t --shot $OUT/m-$t.png; done
