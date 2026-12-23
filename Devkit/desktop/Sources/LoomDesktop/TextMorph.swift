import CLoomHost
import Foundation
import LoomCore
import LoomGeometry

typealias TextMorph = LoomTextMorph<Typesetter.Placed>

extension Typesetter.Placed {
    private static let mostLetters = 600

    var letters: [TextMorphGlyph]? {
        guard content.quotes.isEmpty, content.backgrounds.isEmpty, !content.marks.contains(where: { $0.image != nil || $0.spoiler }) else { return nil }
        var found: [TextMorphGlyph] = [], styles: [Int] = [], ends: [Int] = [], byte = 0, line = 0, span = 0
        for part in content.spans {
            var hasher = Hasher()
            hasher.combine(part.face)
            hasher.combine(part.flags)
            hasher.combine(part.kern)
            hasher.combine((content.tint ?? part.ink).packed)
            styles.append(hasher.finalize())
            ends.append((ends.last ?? 0) + part.text.utf8.count)
        }
        for letter in TextMorphDiff.graphemes(string as NSString) {
            let start = byte
            byte += letter.text.utf8.count
            while line + 1 < block.lines, start >= block.start(line + 1) { line += 1 }
            while span + 1 < ends.count, start >= ends[span] { span += 1 }
            guard letter.kind != .space else { continue }
            let extent = block.extent(line, start..<byte)
            guard extent.right > extent.left else { continue }
            guard found.count < Self.mostLetters else { return nil }
            let x = Double(origin.x) + block.lead(line, width: width, align: align) + extent.left, y = Double(origin.y) + block.baselines[line]
            found.append(TextMorphGlyph(location: letter.location, line: line, ink: CGPoint(x: x, y: y),
                                        frame: CGRect(x: x, y: y - block.ascent, width: extent.right - extent.left, height: block.ascent + block.descent), style: styles[span]))
        }
        return found.isEmpty ? nil : found
    }
}

extension TextMorph {
    mutating func change(from old: Typesetter.Placed, to new: Typesetter.Placed, shift: CGPoint, curve: LoomCurve?, at time: Double) -> Bool {
        guard let from = old.letters, let to = new.letters else { return false }
        change(from: (old, from), to: (new, to), pairs: TextMorphDiff.pairs(old.string as NSString, new.string as NSString), shift: shift,
               lines: max(old.block.lines, new.block.lines), curve: curve, at: time)
        return true
    }
}

extension Canvas {
    func letters(_ letters: [TextMorph.Letter]) {
        var i = 0
        while i < letters.count {
            let first = letters[i]
            var box = first.glyph.frame, next = i + 1
            while next < letters.count, first.scale == 1, Self.travel(first, letters[next]), touch(box, letters[next].glyph.frame) {
                box = box.union(letters[next].glyph.frame)
                next += 1
            }
            draw(first, box)
            i = next
        }
    }

    private static func travel(_ a: TextMorph.Letter, _ b: TextMorph.Letter) -> Bool {
        b.scale == 1 && a.opacity == b.opacity && a.content.block === b.content.block && a.glyph.line == b.glyph.line
            && abs(a.offset.x - b.offset.x) < 0.001 && abs(a.offset.y - b.offset.y) < 0.001
    }

    private func touch(_ a: CGRect, _ b: CGRect) -> Bool { abs(a.maxX - b.minX) < 0.01 || abs(b.maxX - a.minX) < 0.01 }

    private func draw(_ letter: TextMorph.Letter, _ box: CGRect) {
        let placed = letter.content, block = placed.block, line = letter.glyph.line, x = Double(box.midX), y = Double(box.midY), room = -box.height / 2
        var canvas = moved(Double(letter.offset.x), Double(letter.offset.y), opacity: letter.opacity)
        if letter.scale != 1 { canvas.t = Affine.translation(-x, -y).then(.scale(letter.scale, letter.scale)).then(.translation(x, y)).then(canvas.t) }
        let start = canvas.t.apply(Double(placed.origin.x) + block.lead(line, width: placed.width, align: placed.align), Double(placed.origin.y) + block.baselines[line])
        let tint = placed.content.tint
        canvas.clipped(to: canvas.t.area(box.insetBy(dx: 0, dy: room))) { canvas in
            loom_text_paint(block.id, UInt32(line), Float(start.x), Float(start.y), Float(canvas.t.magnitude), Float(canvas.alpha), tint != nil, (tint ?? .clear).packed)
        }
    }
}
