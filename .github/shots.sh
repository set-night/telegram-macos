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
cat > r.loom <<"LOOM"
HStack(spacing: 30) {
    ZStack { Image("cover").contentMode(.fill).frame(width: 140, height: 140).blur(12) }.frame(width: 140, height: 140).cornerRadius(70).clip()
    ZStack { Image("cover").contentMode(.fill).frame(width: 140, height: 140).blur(12) }.frame(width: 140, height: 140).cornerRadius(24).clip()
    Image("cover").contentMode(.fill).frame(width: 140, height: 140).blur(4)
}.padding(20).fillWidth().fillHeight()
LOOM
LoomDesktop r.loom --media m.json --size 520x200 --shot $OUT/r.png
