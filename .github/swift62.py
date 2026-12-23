import pathlib, sys
path = pathlib.Path(sys.argv[1], "Devkit/desktop/Sources/LoomDesktop/Painter.swift")
text = path.read_text()
old = """            let height = height ?? min(rect.width, rect.height * 1.25)
            image(e, face(e, name), c, CGRect(x: x + rect.minX, y: y + rect.midY - height / 2, width: rect.width, height: height), Radii())"""
new = """            let side = CGFloat(height ?? Double(min(rect.width, rect.height * 1.25)))
            image(e, face(e, name), c, CGRect(x: x + rect.minX, y: y + rect.midY - side / 2, width: rect.width, height: side), Radii())"""
print("Swift 6.2 help for Painter.swift:", text.count(old), "place")
path.write_text(text.replace(old, new))
