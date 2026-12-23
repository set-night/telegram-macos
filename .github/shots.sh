python3 - <<"PY"
import json
def t(a,l,d,**k): return {"colors":dict({"accent":a,"link":l},**k),"fonts":{},"isDark":d}
json.dump({"Day":t("#2481cc","#2481cc",False),"Night":t("#2ea6ff","#62bcf9",True)},open("themes.json","w"))
PY
cat > k.loom <<"LOOM"
VStack(alignment: .leading, spacing: 12) {
    Text("By signing up you agree to the [Terms of Service](terms) and the [Privacy Policy](privacy).").markdown().frame(width: 300)
    Text(spans: [["text": "Write to "], ["text": "@durov", "link": "peer"], ["text": " or open "], ["text": "telegram.org", "link": "url"]])
    HStack(spacing: 10) { Text("accent").color("accent") Text("link").color("link") }
}.padding(16).background(.card).cornerRadius(12).padding(16).fillWidth().fillHeight()
LOOM
for t in Day Night; do LoomDesktop k.loom --theme themes.json:$t --size 364x180 --shot $OUT/k-$t.png; done
