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
    HStack(spacing: 14) {
        ZStack {
            Rect().fill("#1d4f91").cornerRadius(16).frame(width: 130, height: 80).rotation(12)
            Rect().gradient(colors: [clear, "#ffffffcc", clear], angle: 45).cornerRadius(16).frame(width: 130, height: 80).rotation(12)
        }.frame(width: 170, height: 110)
        ZStack {
            Rect().fill("#1d4f91").cornerRadius(16).frame(width: 130, height: 80).rotation(12)
            Rect().gradient(colors: [clear, "#ffffffcc", clear], angle: 90).cornerRadius(16).frame(width: 130, height: 80).rotation(12)
        }.frame(width: 170, height: 110)
    }
}.padding(16).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop g.loom --size 390x400 --theme $t --shot $OUT/g-$t.png; done
