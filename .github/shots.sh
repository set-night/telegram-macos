f=$(mktemp -d)/sf.swift
cat > $f <<'SWIFTEOF'
import AppKit
for size in [11, 12, 13, 14, 15, 17, 20, 26] as [CGFloat] {
    let font = NSFont.systemFont(ofSize: size), line = floor(CTFontGetAscent(font) + CTFontGetDescent(font)), room = line - 2 * floor(line * 0.12)
    let tops = ["Å", "É", "Ế"].map { letter -> String in
        let ink = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(NSAttributedString(string: letter, attributes: [.font: font])), .useGlyphPathBounds)
        return "\(letter) \(String(format: "%.2f", ink.maxY - room))"
    }
    print("SF \(size): room above the baseline \(room), above the box: \(tops.joined(separator: ", "))")
}

SWIFTEOF
echo SF-START; swift $f; echo SF-END
