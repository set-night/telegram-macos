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
( set -o pipefail
cd ../..
swift test --filter Loom3DPortableTests 2>&1 | tee "$RUNNER_TEMP/all.txt" | tail -40 > "$OUT/loom3d.txt"; code=$?
grep -E 'error:' "$RUNNER_TEMP/all.txt" >> "$OUT/loom3d.txt"; exit $code
)
