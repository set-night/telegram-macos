import Foundation
import LoomGeometry

public struct TextMorphTiming: Equatable {
    public static let defaultDuration = 0.32

    public let duration: Double
    public let settle: Double
    public let fadeOut: Double
    public let fadeIn: Double
    public let lead: Double
    private let fades: Double

    public init(curve: LoomCurve?) {
        duration = min(0.6, max(0.15, curve?.duration ?? Self.defaultDuration))
        fades = max(duration, Self.defaultDuration)
        fadeOut = fades * 0.35
        fadeIn = fades * 0.55
        lead = fades * 0.3
        if let curve {
            if case .spring = curve.kind {
                settle = max(duration, curve.duration)
            } else {
                settle = curve.duration + curve.delay
            }
        } else {
            settle = duration
        }
    }

    public func step(lines: Int) -> Double {
        lines > 1 ? min(0.025, fades * 0.4 / Double(lines - 1)) : 0
    }
}

public struct TextMorphGlyph: Equatable {
    public let location: Int
    public let line: Int
    public let ink: CGPoint
    public let frame: CGRect
    public let cell: CGRect
    public let style: Int

    public init(location: Int, line: Int, ink: CGPoint, frame: CGRect, cell: CGRect = .zero, style: Int) {
        self.location = location
        self.line = line
        self.ink = ink
        self.frame = frame
        self.cell = cell
        self.style = style
    }

    fileprivate func looksLike(_ other: Self) -> Bool {
        style == other.style && abs(frame.width - other.frame.width) < 0.01 && abs(frame.height - other.frame.height) < 0.01
    }
}

public struct TextMorphGlyphPlan: Equatable {
    public struct Move: Equatable {
        public let old: Int
        public let new: Int
        public let from: CGPoint
        public let ghost: Ghost?
    }

    public struct Ghost: Equatable {
        public let from: CGPoint
        public let to: CGPoint
    }

    public struct Fade: Equatable {
        public let glyph: Int
        public let delay: Double
    }

    public let moves: [Move]
    public let removed: [Fade]
    public let inserted: [Fade]
    public let removalEnd: Double
    public let insertionEnd: Double

    public init(from old: [TextMorphGlyph], to new: [TextMorphGlyph], pairs: [Int: Int], sameInk: Bool, shift: CGPoint, timing: TextMorphTiming,
                lines: Int, firstLine: Int = 0) {
        var newAt: [Int: Int] = [:]
        newAt.reserveCapacity(new.count)
        for (j, glyph) in new.enumerated() where newAt[glyph.location] == nil { newAt[glyph.location] = j }
        let step = timing.step(lines: lines)
        var taken = [Bool](repeating: false, count: new.count)
        var moves: [Move] = [], removed: [Fade] = [], inserted: [Fade] = []
        for (i, glyph) in old.enumerated() {
            guard let location = pairs[glyph.location], let j = newAt[location], !taken[j] else {
                removed.append(Fade(glyph: i, delay: Double(max(0, glyph.line - firstLine)) * step))
                continue
            }
            taken[j] = true
            let target = new[j]
            let ghost = sameInk && glyph.looksLike(target) ? nil : Ghost(
                from: CGPoint(x: glyph.frame.midX + shift.x, y: glyph.frame.midY + shift.y),
                to: CGPoint(x: glyph.frame.midX + target.ink.x - glyph.ink.x, y: glyph.frame.midY + target.ink.y - glyph.ink.y)
            )
            moves.append(Move(old: i, new: j, from: CGPoint(x: target.frame.midX + glyph.ink.x - target.ink.x + shift.x,
                                                            y: target.frame.midY + glyph.ink.y - target.ink.y + shift.y), ghost: ghost))
        }
        var insertionEnd = 0.0
        for j in new.indices where !taken[j] {
            let delay = timing.lead + Double(max(0, new[j].line - firstLine)) * step
            inserted.append(Fade(glyph: j, delay: delay))
            insertionEnd = max(insertionEnd, delay + timing.fadeIn)
        }
        self.moves = moves
        self.removed = removed
        self.inserted = inserted
        self.insertionEnd = insertionEnd
        removalEnd = timing.fadeOut + Double(max(0, lines - 1)) * step
    }

    public static func editedLines(_ old: [TextMorphGlyph], _ new: [TextMorphGlyph]) -> (first: Int, count: Int) {
        var first = Int.max, last = 0
        for glyphs in [old, new] {
            for glyph in glyphs {
                first = min(first, glyph.line)
                last = max(last, glyph.line)
            }
        }
        return first <= last ? (first, last - first + 1) : (0, 1)
    }
}
