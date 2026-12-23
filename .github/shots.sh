cat > r.loom <<"LOOM"
VStack(alignment: .leading, spacing: 12) {
    Text("שלום לכולם וברוכים הבאים")
    Text(spans: [["text": "אחד "], ["text": "שתיים", "size": 22], ["text": " שלוש one (4)"]])
    Text(spans: [["text": "ראשון "], ["text": "E", "image": "check"], ["text": " שני"]])
    Text("שלום לכולם וברוכים הבאים one two").lineLimit(1).frame(width: 150)
    Text { Span("אבג "); Span("12").background(.red); Span(" דהו") }
    Text { Span("one "); Span("שלום").background(.red); Span(" two") }
}.font(size: 16).padding(20).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop r.loom --size 340x300 --scale 2 --theme $t --shot $OUT/rtl-$t.png; done
