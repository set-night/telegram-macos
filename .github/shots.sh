mkdir -p ic; printf '<svg width="10" height="10" viewBox="0 0 10 10"><circle cx="5" cy="5" r="5" fill="#ff3b30"/></svg>' > ic/dot.svg; echo '{"dot":{"file":"dot.svg"}}' > ic/icons.json
cat > r.loom <<"LOOM"
component Row(name) { VStack(alignment: .leading, spacing: 3) { Text(name).font(size: 10).color(.secondary) content } }
VStack(alignment: .leading, spacing: 10) {
    Row(name: "one two three, with a picture, a larger word, a link") { VStack(alignment: .leading, spacing: 2) {
        Text("אחד שתיים שלוש")
        Text(spans: [["text": "אחד "], ["text": "x", "image": "dot"], ["text": " שתיים שלוש"]])
        Text(spans: [["text": "אחד "], ["text": "שתיים", "size": 17], ["text": " שלוש"]])
        Text(spans: [["text": "אחד "], ["text": "שתיים", "link": "a", "underline": true], ["text": " שלוש (4) five"]]) } }
    Row(name: "natural alignment, cut line") { VStack(spacing: 2) {
        Text("Anna").textAlign(.natural).frame(width: 220).background(.surface)
        Text("אנה ברג").textAlign(.natural).frame(width: 220).background(.surface)
        Text("ברוכים הבאים לקבוצה החדשה שלנו, כאן מדברים").textAlign(.natural).lineLimit(1).frame(width: 220).background(.surface) } }
    Row(name: "wrapped") { Text("ברוכים הבאים לקבוצה של Telegram Desktop החדשה, כאן מדברים על הכול.").textAlign(.natural).frame(width: 220).background(.surface) }
}.padding(14).background(.card).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop r.loom --icons ic --size 340x290 --theme $t --shot $OUT/r-$t.png; done
cat > l.loom <<"LOOM"
VStack(alignment: .leading, spacing: 10) {
    HStack(alignment: .top, spacing: 8) { for s in [11, 12, 13, 14, 15, 17, 26] { Text("Ågj\nÉqy\nHgp").font(size: s).background("accent@0.25") } }
    HStack(spacing: 10) {
        Circle().fill(.accent).frame(width: 50, height: 50)
        VStack(alignment: .leading, spacing: 0) {
            Text("Anna Berg").font(size: 13, weight: "semibold")
            Text("The new release is ready. I will send you the build this evening, please try the search.").color(.secondary).lineLimit(2)
        }.fillWidth()
    }.padding(10).background(.card).cornerRadius(10).frame(width: 340)
    Text("A longer message at 15 points. It wraps to several lines, so the height of a line adds up and moves everything that stands below it.").font(size: 15).frame(width: 340)
    Rect().fill(.accent).frame(width: 340, height: 2)
}.padding(14).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop l.loom --size 420x340 --theme $t --shot $OUT/l-$t.png; done
