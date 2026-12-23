cat > t.loom <<"LOOM"
VStack(alignment: .leading, spacing: 12) {
    Text { Span("one "); Span("two").background(.red); Span(" three") }
    Text { Span("one "); Span("שלום").background(.red); Span(" two") }
    Text { Span("אבג "); Span("12").background(.red); Span(" דהו") }
    Text { Span("שלום "); Span("עולם טוב").background(.red).link("a"); Span(" לכולם") }
    Text { Span("שלום "); Span("עולם").badge(.red); Span(" טוב ").underline(); Span("לכולם").pill(.red) }
    Text { Span("שלום עולם "); Span("this background wraps, גם בעברית, over two lines").background(.red); Span(" סוף") }.frame(width: 220)
}.font(size: 16).padding(20).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop t.loom --size 340x300 --scale 2 --theme $t --shot $OUT/bg-$t.png; done
