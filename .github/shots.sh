cat > g.loom <<"LOOM"
let clear = "#ffffff00"
VStack(spacing: 14) {
    HStack(spacing: 14) {
        ZStack(alignment: .topLeading) {
            Rect().gradient(colors: ["#1d4f91", "#2a9ef1"], angle: 45).cornerRadius(16).fillWidth().fillHeight()
            ZStack(alignment: .topLeading) {
                Rect().gradient(colors: ["#FFFFFF00", "#FFFFFF00", "#FFFFFF1F", "#FFFFFF00", "#FFFFFF00"], stops: [0, 1.14 / 3, 1.28 / 3, 1.42 / 3, 1], start: [0, 0], end: [1, 1])
                    .frame(width: 330, height: 330).pixelSnap(false).offset(x: -70, y: -90)
            }.frame(width: 170, height: 110, alignment: .topLeading).clip()
        }.frame(width: 170, height: 110)
        ZStack {
            Rect().fill("#1d4f91").cornerRadius(16).fillWidth().fillHeight()
            Rect().gradient(colors: [clear, color("#ffffff", opacity: 0.35 * 0.8), color("#ffffff", opacity: 0.8), color("#ffffff", opacity: 0.35 * 0.8), clear], stops: [0, 0.3, 0.5, 0.7, 1], start: [0, 0], end: [1, 1]).cornerRadius(16).fillWidth().fillHeight()
        }.frame(width: 170, height: 110)
    }
    HStack(spacing: 14) {
        Rect().gradient(colors: ["#6B93FF", "#976FFF", "#E46ACE"], start: [0, 1], end: [1, 0]).cornerRadius(16).frame(width: 170, height: 110)
        Rect().gradient(colors: ["#ff3b30", "#34c759", "#007aff"], start: [0, 1], end: [1, 0]).cornerRadius(16).frame(width: 170, height: 110).opacity(0.5)
    }
}.padding(16).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop g.loom --size 390x270 --theme $t --shot $OUT/g-$t.png; done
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
python3 - <<"PY"
import struct,zlib,math
n=640
rows=[]
for y in range(n):
    r=bytearray([0])
    for x in range(n):
        d=math.hypot(x-220,y-250); s=((x//80)+(y//80))%2
        c=(250,120,60) if d<150 else ((30,40,110) if s else (90,200,210))
        r+=bytes(c)
    rows.append(bytes(r))
def k(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d))
open("cover.png","wb").write(b"\x89PNG\r\n\x1a\n"+k(b"IHDR",struct.pack(">IIBBBBB",n,n,8,2,0,0,0))+k(b"IDAT",zlib.compress(b"".join(rows)))+k(b"IEND",b""))
open("m.json","w").write("{\"cover\": \"cover.png\"}")
PY
cat > p.loom <<"LOOM"
component Backdrop(source, palette) {
    ZStack(alignment: .top) {
        Rect().fill(palette == nil ? .card : "#111827").fillWidth().fillHeight()
        if palette != nil {
            Rect().gradient(colors: [palette.top, palette.bottom], angle: 135).frame(height: 380).fillWidth()
            Rect().gradient(colors: ["#101824@0.62", "#111827"], angle: 90).frame(height: 380).fillWidth()
        }
        Image(source).contentMode(.fill).frame(width: 380, height: 380).blur(44).opacity(palette == nil ? 0.14 : 0.20)
        Rect().gradient(colors: [color(palette == nil ? .card : "#111827", opacity: 0), palette == nil ? .card : "#111827"], angle: 90).frame(height: 380).fillWidth()
    }.fillWidth().fillHeight().clip()
}
component Player(palette) {
    ZStack(alignment: .top) {
        Backdrop(source: "cover", palette: palette)
        VStack(spacing: 10) {
            Image("cover").contentMode(.fill).frame(width: 150, height: 150).cornerRadius(16)
            Text("Midnight Train").font(size: 20, weight: "bold").color(palette == nil ? .text : "#ffffff")
            Text("Northern Lights").color(palette == nil ? .secondary : "#ffffffaa")
        }.padding(top: 60)
    }.frame(width: 380, height: 420).clip()
}
HStack(spacing: 0) { Player(palette: nil) Player(palette: ["top": "#5b3a8c", "bottom": "#1e4d7a"]) }.fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop p.loom --media m.json --size 760x420 --theme $t --shot $OUT/b-$t.png; done
