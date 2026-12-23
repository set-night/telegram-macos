cat > t.loom <<"LOOM"
component Row(name) { VStack(alignment: .leading, spacing: 3) { Text(name).font(size: 10).color(.secondary) content } }
VStack(alignment: .leading, spacing: 10) {
    Row(name: "line boxes 11 12 13 14 15 17") { HStack(alignment: .top, spacing: 6) { for s in [11, 12, 13, 14, 15, 17] { Text("Hg\nHg\nHg\nHg\nHg").font(size: s).background("#ff000040") } } }
    Row(name: "markdown link, link token, accent token") { HStack(spacing: 10) { Text("[markdown](a)").markdown() Text("link").color("link") Text("accent").color("accent") } }
    Row(name: "natural: Latin, Hebrew, plain Hebrew") { VStack(spacing: 2) {
        Text("Hello").textAlign(.natural).frame(width: 260).background(.card)
        Text("שלום עולם").textAlign(.natural).frame(width: 260).background(.card)
        Text("שלום עולם").frame(width: 260).background(.card) } }
    Row(name: "Hebrew 1 2 3: one style, size change, picture") { VStack(alignment: .leading, spacing: 2) {
        Text("אחד 1 שתיים 2 שלוש 3")
        Text(spans: [["text": "אחד 1 "], ["text": "שתיים 2", "size": 17], ["text": " שלוש 3"]])
        Text(spans: [["text": "אחד 1 "], ["text": "x", "image": "dot"], ["text": " שלוש 3"]]) } }
    Row(name: "balance, then plain") { HStack(alignment: .top, spacing: 10) {
        Text("Connect to fragment.com with your wallet now").textAlign(.center).lineBreak(.balance).frame(width: 200).background(.card)
        Text("Connect to fragment.com with your wallet now").textAlign(.center).frame(width: 200).background(.card) } }
    Row(name: "badge, pill, background, code") { HStack(spacing: 14) {
        Text { Span(" BETA ").badge(.accent).color(.accentText).size(11).weight("bold") }
        Text(spans: [["text": "Topic", "background": "accent@0.2", "pill": true]]).padding(h: 10, top: 2, bottom: 3)
        Text(spans: [["text": "word "], ["text": "marked", "background": "accent@0.3"], ["text": " word"]])
        Text(spans: [["text": "text "], ["text": "code", "mono": true, "code": true], ["text": " text"]]) } }
}.padding(14).fillWidth().fillHeight()
LOOM
printf '<svg width="10" height="10" viewBox="0 0 10 10"><circle cx="5" cy="5" r="5" fill="#ff0000"/></svg>' > dot.svg
mkdir -p ic; cp dot.svg ic/dot.svg; echo '{"dot":{"file":"dot.svg"}}' > ic/icons.json
for t in Day Night; do LoomDesktop t.loom --icons ic --size 460x480 --theme $t --shot $OUT/t-$t.png; done
echo '{"Night":{"colors":{"accent":"#2ea6ffff","link":"#62bcf9ff"},"fonts":{},"isDark":true}}' > th.json
LoomDesktop t.loom --icons ic --size 460x480 --theme-file th.json --theme Night --shot $OUT/t-Night.png || true
