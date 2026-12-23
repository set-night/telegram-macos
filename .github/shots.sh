cat > field.loom <<'D'
meta background = "card"
state text = ""
VStack(spacing: 12, alignment: .leading) {
    Text("A field that was emptied after a long text").font(size: 13).color(.secondary)
    TextField("Write a message...", text: $text).onTap { text = "" }.frame(width: 260, height: 32).cornerRadius(16).id("field")
}.padding(20)
D
for theme in Day Night; do
    LoomDesktop field.loom --size 300x110 --theme $theme --click 100,66 --type "a text that is much longer than the field and moves its content to the left" --key enter --wait 0.1 --shot "$OUT/field-$theme.png"
done
