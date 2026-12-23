python3 - <<'P'
for p,a,b in [("Sources/LoomDesktop/Options.swift","        case click(Double, Double),","        case raw(UInt32, Double, Double), click(Double, Double),"),
 ("Sources/LoomDesktop/Options.swift",'            case "--menu":','            case "--press", "--release": let v = try numbers(value, 2, argument); steps.append(.raw(argument == "--press" ? 1 : 2, v[0], v[1]))\n            case "--menu":'),
 ("Sources/LoomDesktop/Window.swift","    case let .click(x, y): press","    case let .raw(kind, x, y): loom_host_send_mouse(kind, Float(x), Float(y), false, 1)\n    case let .click(x, y): press")]:
    s=open(p).read(); assert s.count(a)==1,(p,a); open(p,"w").write(s.replace(a,b))
P
swift build --product LoomDesktop
cat > ripple.loom <<'L'
VStack(spacing: 14) {
    VStack(spacing: 0) {
        for row in ["Notifications", "Privacy", "Devices"] key row {
            Text(row).padding(14).fillWidth().hoverColor(.highlight).ripple("#8080804D").onTap {}
        }
    }.background(.card).cornerRadius(14).clip()
    HStack(spacing: 14) {
        Text("Send").color("#FFFFFF").padding(12).frame(width: 130).background(.accent).cornerRadius(20).ripple("#FFFFFF60").onTap {}
        Text("Cancel").padding(12).frame(width: 130).background(.card).cornerRadius(20).ripple("#8080804D").onTap {}
    }
}.padding(16).fillWidth().fillHeight().background(.groupedBackground)
L
for t in Day Night; do
  s="LoomDesktop ripple.loom --size 320x230 --scale 2 --theme $t"
  for w in 0.03 0.08 1; do
    $s --press 60,30 --wait $w --shot "$OUT/row-$w-$t.png"
    $s --press 50,185 --wait $w --shot "$OUT/button-$w-$t.png"
  done
  $s --press 50,185 --wait 0.3 --release 50,185 --wait 0.1 --shot "$OUT/fade-$t.png"
done
