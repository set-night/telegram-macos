python3 - <<'P'
for p,a,b in [("Sources/LoomDesktop/Options.swift","        case click(Double, Double),","        case raw(UInt32, Double, Double), click(Double, Double),"),
 ("Sources/LoomDesktop/Options.swift",'            case "--menu":','            case "--press", "--pull", "--release": let v = try numbers(value, 2, argument); steps.append(.raw(argument == "--press" ? 1 : argument == "--pull" ? 3 : 2, v[0], v[1]))\n            case "--menu":'),
 ("Sources/LoomDesktop/Window.swift","    case let .click(x, y): press","    case let .raw(kind, x, y): loom_host_send_mouse(kind, Float(x), Float(y), false, 1)\n    case let .click(x, y): press")]:
    s=open(p).read(); assert s.count(a)==1,(p,a); open(p,"w").write(s.replace(a,b))
P
swift build --product LoomDesktop
cat > dim.loom <<'L'
state on = true
state level = 0.6
state name = "Anna"
VStack(spacing: 12) {
    HStack(spacing: 10) { Text("Saved Messages") }.padding(12).fillWidth().background(.card).hoverColor(.highlight).cornerRadius(10).onTap {}
    Button { Text("Done").color("#FFFFFF") }.padding(12).fillWidth().background(.accent).pressColor("#1B6FB5").cornerRadius(10).onTap {}
    HStack { Text("Notifications"); Spacer(); Toggle(isOn: $on) }.fillWidth()
    Slider(value: $level).fillWidth().frame(height: 20)
    TextField("Name", text: $name).fillWidth().frame(height: 32)
}.padding(16).fillWidth().fillHeight().background(.background)
L
cat > tint.loom <<'L'
VStack(spacing: 12) {
    Button { Text("Tint on press").pressTint("#E0453A") }.padding(12).fillWidth().background(.card).pressOpacity(1).cornerRadius(10).onTap {}
    Button { Text("Tint on hover").hoverTint("#E0453A") }.padding(12).fillWidth().background(.card).pressOpacity(1).cornerRadius(10).onTap {}
}.padding(16).fillWidth().fillHeight().background(.background)
L
cat > nest.loom <<'L'
VStack(spacing: 12) {
    HStack { Text("Row with a button"); Spacer(); Text("Close").padding(8).hoverColor("#E0453A60").cornerRadius(8).onTap {} }
        .padding(8).fillWidth().background(.card).hoverColor("#8080804D").cornerRadius(10).onTap {}
    ZStack {
        HStack { Text("Row below a badge") }.padding(14).fillWidth().background(.card).hoverColor("#8080804D").cornerRadius(10).onTap {}
        HStack { Spacer(); Text("NEW").font(size: 11).padding(6) }.fillWidth()
    }
}.padding(16).fillWidth().fillHeight().background(.background)
L
for t in Day Night; do
  d="LoomDesktop dim.loom --size 300x270 --theme $t"
  $d --shot "$OUT/rest-$t.png"
  i=0; for p in 60,36 60,92 262,150 174,184 60,206; do i=$((i+1)); $d --press $p --wait 1 --shot "$OUT/dim-$i-$t.png"; done
  $d --press 60,92 --pull 60,250 --wait 1 --shot "$OUT/left-$t.png"
  n="LoomDesktop tint.loom --size 300x130 --theme $t"
  $n --press 60,36 --wait 1 --shot "$OUT/tint-press-$t.png"
  $n --hover 60,90 --wait 1 --shot "$OUT/tint-hover-$t.png"
  n="LoomDesktop nest.loom --size 300x130 --theme $t"
  $n --hover 255,36 --wait 1 --shot "$OUT/nest-$t.png"
  $n --hover 150,92 --wait 1 --shot "$OUT/covered-$t.png"
done
