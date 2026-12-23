cat > f.loom <<"LOOM"
let size = [240, 150]
func pitch(f) = 3.141592653589793 / 3 * f * (2 - f)
func scaleOf(f) = 1 + (0.19 - 1) * f
func depth(f) = -f / 650
func of(k, sn, cn, d, a, b) = [k, 0, 0, 0, k * sn * a, k * cn + k * sn * b, k * sn, k * sn * d, cn * a, -sn + cn * b, cn, cn * d, 0, 0, 0, 1]
func fold(f) = of(scaleOf(f), sin(pitch(f)), cos(pitch(f)), depth(f), -depth(f) * size[0] / 2, -depth(f) * size[1] / 2)
component Card(m) {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#1d4f91", "#2a9ef1"], angle: 45).fillWidth().fillHeight()
        Circle().fill("#ffffff40").frame(width: 120, height: 120).margin(leading: 170, top: 70)
        Text("1 024.50 Grams").font(size: 20, weight: "bold").color("#ffffff").margin(leading: 18, top: 60)
        Text("UQAx 7f3K Lm92").font(size: 12).color("#ffffffcc").margin(leading: 18, top: 118)
    }.frame(width: size[0], height: size[1]).cornerRadius(20).clip().border("#ffffff", 3).transform(matrix: m)
}
component Bubble(m) {
    ZStack(alignment: .topLeading) {
        ZStack(alignment: .topLeading) {
            Rect().frame(width: 84, height: 84).gradient(colors: ["#ffd36e", "#ff9a5e", "#ff516a"], stops: [0, 0.5, 1], type: "radial", start: [0.35, 0.25], end: [1.1, 1.0])
            Rect().frame(width: 34, height: 18).gradient(colors: ["#ffffffcc", "#ffffff00"], type: "radial", start: [0.5, 0.5], end: [1, 1]).rotation(-30).margin(leading: 14, top: 12)
            Rect().frame(width: 84, height: 84).gradient(colors: ["#ffffff", "#ffffff20"], angle: 90).mask(path: "M42 3 A39 39 0 1 1 41.9 3 Z", stroke: 3)
        }.frame(width: 84, height: 84).cornerRadius(42).clip().transform(matrix: m)
        Text("🎁").font(size: 34).margin(leading: 21, top: 20)
    }.frame(width: 84, height: 84)
}
VStack(spacing: 24) {
    HStack(spacing: 60) { Card(m: [1, 0, 0, 1, 0, 0]) Card(m: [0.95, 0.12, -0.3, 0.95, 0, 0]) Card(m: fold(0.5)) }
    HStack(spacing: 50) {
        Bubble(m: [1, 0, 0, 1, 0, 0]) Bubble(m: [1.25, 0, 0, 0.85, 0, 0]) Bubble(m: [1.08, 0.22, 0.22, 1.08, 0, 0]) Bubble(m: [1.02, -0.35, -0.35, 1.02, 0, 0])
        ZStack { Bubble(m: [1.2, 0.3, 0.3, 0.9, 0, 0]) }.rotation(45)
    }
    HStack(spacing: 60) {
        Rect().fill("accent").frame(width: 80, height: 60).cornerRadius(14).border("#ff516a", 6).transform(matrix: [1, 0, 0.6, 1, 0, 0])
        Rect().frame(width: 80, height: 60).cornerRadius(14).border("#ff516a", 5).dash([12, 6]).transform(matrix: [1.5, 0, 0.4, 0.7, 0, 0])
        Path("M10 50 L40 10 L70 50 Z").fill("clear").border("accent", 8).lineJoin("round").frame(width: 80, height: 60).transform(matrix: [1.6, 0.2, 0, 0.7, 0, 0])
        Path("M5 30 C25 -20 45 80 75 30").fill("clear").border("#34c759", 8).lineCap("round").frame(width: 80, height: 60).transform(matrix: [-1.3, 0.3, 0.2, 0.7, 0, 0])
        Text("Slant").font(size: 26, weight: "bold").padding(10).background("accent").cornerRadius(10).transform(matrix: [1, 0.2, 0.5, 1, 0, 0])
        Rect().gradient(colors: ["#ff0000", "#0000ff"], angle: 0).frame(width: 80, height: 60).transform(matrix: [1, 0, 0.8, 1, 0, 0])
    }
}.padding(30).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop f.loom --size 960x480 --scale 2 --theme $t --shot $OUT/slant-$t.png; done
