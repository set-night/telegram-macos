import Foundation
import LoomGeometry

public struct LoomTextMorph<Content> {
    public struct Letter {
        public let content: Content
        public let glyph: TextMorphGlyph
        public let offset: CGPoint
        public let scale: Double
        public let opacity: Double
    }

    private struct Pose {
        var x = 0.0, y = 0.0, scale = 1.0, opacity = 1.0

        func moved(_ dx: Double, _ dy: Double) -> Pose { Pose(x: x + dx, y: y + dy, scale: scale, opacity: opacity) }
    }

    private struct Item {
        var content: Content
        var glyph: TextMorphGlyph
        var from: Pose
        var to = Pose()
        let move: LoomCurve
        let fade: LoomCurve
        let start: Double

        func pose(at time: Double) -> Pose {
            let moved = move.progress(at: time - start), faded = fade.progress(at: time - start)
            func mix(_ a: Double, _ b: Double, _ progress: Double) -> Double { progress >= 1 ? b : a + (b - a) * progress }
            return Pose(x: mix(from.x, to.x, moved), y: mix(from.y, to.y, moved), scale: mix(from.scale, to.scale, moved),
                        opacity: max(0, min(1, mix(from.opacity, to.opacity, faded))))
        }
    }

    private var leaving: [Item] = []
    private var staying: [Item] = []
    private var end = -Double.infinity

    public init() {}

    public func isRunning(at time: Double) -> Bool { time < end }

    public func letters(at time: Double) -> [Letter] {
        (leaving + staying).compactMap { item in
            let pose = item.pose(at: time)
            guard pose.opacity > 0 else { return nil }
            return Letter(content: item.content, glyph: item.glyph, offset: CGPoint(x: pose.x, y: pose.y), scale: pose.scale, opacity: pose.opacity)
        }
    }

    public mutating func replace(_ content: Content, _ glyphs: [TextMorphGlyph]) -> Bool {
        guard glyphs.map(\.location) == staying.map(\.glyph.location) else { return false }
        for i in glyphs.indices { (staying[i].content, staying[i].glyph) = (content, glyphs[i]) }
        return true
    }

    public mutating func change(from old: (content: Content, glyphs: [TextMorphGlyph]), to new: (content: Content, glyphs: [TextMorphGlyph]), pairs: [Int: Int],
                                shift: CGPoint, lines: Int, curve: LoomCurve?, at time: Double) {
        let timing = TextMorphTiming(curve: curve), dx = Double(shift.x), dy = Double(shift.y)
        let plan = TextMorphGlyphPlan(from: old.glyphs, to: new.glyphs, pairs: pairs, sameInk: true, shift: shift, timing: timing, lines: lines)
        let shown = staying.count == old.glyphs.count ? staying.map { $0.pose(at: time) } : old.glyphs.map { _ in Pose() }
        func ease(_ duration: Double, _ delay: Double = 0) -> LoomCurve { LoomCurve(kind: .timing("easeOut"), duration: duration, delay: delay) }
        func glide(_ duration: Double, _ delay: Double = 0) -> LoomCurve { LoomCurve(kind: .bezier(0.22, 1, 0.36, 1), duration: duration, delay: delay) }
        func offset(_ glyph: TextMorphGlyph, _ point: CGPoint) -> (x: Double, y: Double) { (Double(point.x - glyph.frame.midX), Double(point.y - glyph.frame.midY)) }
        let travel = curve ?? glide(timing.duration), dissolve = ease(timing.duration)
        var left = leaving.compactMap { item -> Item? in
            guard item.pose(at: time).opacity > 0 else { return nil }
            var item = item
            (item.from, item.to) = (item.from.moved(dx, dy), item.to.moved(dx, dy))
            return item
        }
        for step in plan.removed where shown[step.glyph].opacity > 0 {
            let from = shown[step.glyph].moved(dx, dy)
            left.append(Item(content: old.content, glyph: old.glyphs[step.glyph], from: from, to: Pose(x: from.x, y: from.y - 2, scale: from.scale * 0.82, opacity: 0),
                             move: glide(timing.fadeOut, step.delay), fade: ease(timing.fadeOut, step.delay), start: time))
        }
        var kept: [Int: Item] = [:]
        for step in plan.moves {
            let glyph = new.glyphs[step.new], pose = shown[step.old], start = offset(glyph, step.from)
            var from = pose.moved(start.x, start.y)
            if let ghost = step.ghost {
                let glyph = old.glyphs[step.old], start = offset(glyph, ghost.from), end = offset(glyph, ghost.to)
                left.append(Item(content: old.content, glyph: glyph, from: pose.moved(start.x, start.y), to: Pose(x: end.x, y: end.y, opacity: 0), move: travel, fade: dissolve, start: time))
                from.opacity = 0
            }
            kept[step.new] = Item(content: new.content, glyph: glyph, from: from, move: travel, fade: dissolve, start: time)
        }
        for step in plan.inserted {
            kept[step.glyph] = Item(content: new.content, glyph: new.glyphs[step.glyph], from: Pose(y: 3, scale: 0.88, opacity: 0),
                                    move: glide(timing.fadeIn, step.delay), fade: ease(timing.fadeIn, step.delay), start: time)
        }
        end = time + max(timing.settle, plan.insertionEnd, plan.removed.isEmpty ? 0 : plan.removalEnd)
        for item in left { end = max(end, item.start + item.fade.delay + item.fade.duration) }
        leaving = left
        staying = new.glyphs.indices.compactMap { kept[$0] }
    }
}
