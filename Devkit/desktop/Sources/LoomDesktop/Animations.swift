import Foundation
import LoomCore

protocol Blended: Equatable {
    func blended(_ to: Self, _ t: Double) -> Self
}

extension Double: Blended {
    func blended(_ to: Double, _ t: Double) -> Double { self + (to - self) * t }
}

extension CGPoint: Blended {
    func blended(_ to: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: Double(x).blended(Double(to.x), t), y: Double(y).blended(Double(to.y), t)) }
}

extension CGSize: Blended {
    func blended(_ to: CGSize, _ t: Double) -> CGSize {
        CGSize(width: max(0, Double(width).blended(Double(to.width), t)), height: max(0, Double(height).blended(Double(to.height), t)))
    }
}

extension Insets: Blended {
    func blended(_ to: Insets, _ t: Double) -> Insets {
        func side(_ from: CGFloat, _ to: CGFloat) -> CGFloat { max(0, CGFloat(Double(from).blended(Double(to), t))) }
        return Insets(top: side(top, to.top), leading: side(leading, to.leading), bottom: side(bottom, to.bottom), trailing: side(trailing, to.trailing))
    }
}

extension Radii: Blended {
    func blended(_ to: Radii, _ t: Double) -> Radii {
        var out = Radii()
        out.tl = max(0, tl.blended(to.tl, t))
        out.tr = max(0, tr.blended(to.tr, t))
        out.br = max(0, br.blended(to.br, t))
        out.bl = max(0, bl.blended(to.bl, t))
        return out
    }
}

struct Turn: Blended {
    var sx = 1.0, sy = 1.0, angle = 0.0, x = 0.0, y = 0.0
    let anchor: CGPoint

    init(_ s: ElementStyle) {
        sx = Double(s.scale * s.scaleX) * (s.flipsForRightToLeft ? -1 : 1)
        sy = Double(s.scale * s.scaleY)
        angle = Double(s.rotation)
        x = Double(s.offsetX)
        y = Double(s.offsetY)
        anchor = s.transformAnchor
    }

    func blended(_ to: Turn, _ t: Double) -> Turn {
        var out = to
        out.sx = sx.blended(to.sx, t)
        out.sy = sy.blended(to.sy, t)
        out.angle = angle + (to.angle - angle).remainder(dividingBy: 360) * t
        out.x = x.blended(to.x, t)
        out.y = y.blended(to.y, t)
        return out
    }

    func pose(_ frame: CGRect) -> Affine {
        let place = Affine.translation(Double(frame.minX), Double(frame.minY))
        guard sx != 1 || sy != 1 || angle != 0 || x != 0 || y != 0 else { return place }
        let w = Double(frame.width * anchor.x), h = Double(frame.height * anchor.y)
        return Affine.translation(-w, -h).then(.rotation(angle * .pi / 180)).then(.scale(sx, sy)).then(.translation(w + x, h + y)).then(place)
    }
}

struct Tone: Blended {
    var color: ColorRef?
    var ink: Ink?
    var state = false

    static func == (a: Tone, b: Tone) -> Bool { a.color == b.color }

    func blended(_ to: Tone, _ t: Double) -> Tone {
        let from = ink ?? to.ink?.opaque(0), end = to.ink ?? ink?.opaque(0)
        guard var from, var end else { return to }
        if from.a == 0 { from = end.opaque(0) }
        if end.a == 0 { end = from.opaque(0) }
        return Tone(color: to.color, ink: from.mixed(end, max(0, min(1, t))), state: to.state)
    }
}

struct Track<Value: Blended> {
    private(set) var target: Value
    private var start: (value: Value, time: Double, curve: LoomCurve)?

    init(_ value: Value) { target = value }

    func value(at time: Double) -> Value {
        guard let start else { return target }
        return start.value.blended(target, start.curve.progress(at: time - start.time))
    }

    mutating func aim(_ value: Value, _ curve: LoomCurve?, at time: Double) -> Value {
        if let start, time - start.time >= start.curve.delay + start.curve.duration { self.start = nil }
        if value != target, let curve { start = (self.value(at: time), time, curve) }
        target = value
        return self.value(at: time)
    }

    var running: Bool { start != nil }
}

extension Track where Value == CGPoint {
    mutating func carry(by shift: CGPoint) {
        if let start { self.start = (CGPoint(x: start.value.x + shift.x, y: start.value.y + shift.y), start.time, start.curve) }
        target = CGPoint(x: target.x + shift.x, y: target.y + shift.y)
    }

    mutating func carry(to point: CGPoint) {
        if let start {
            let value = CGPoint(x: start.value.x + point.x - target.x, y: start.value.y + point.y - target.y)
            self.start = (value, start.time, start.curve)
        }
        target = point
    }
}

struct Shown {
    var frame: CGRect
    var padding: Insets
    var opacity: Double
    var turn: Turn
    var radii: Radii
    var fill: Tone
    var border: Double
    var edge: Tone
}

final class Animations {
    private final class Motion {
        weak var element: Element?
        let link: ElementLink
        let host: ObjectIdentifier?
        var paint = 0
        var center: Track<CGPoint>, size: Track<CGSize>, padding: Track<Insets>, opacity: Track<Double>, turn: Track<Turn>
        var radii: Track<Radii>, fill: Track<Tone>, border: Track<Double>, edge: Track<Tone>

        init(_ e: Element, _ look: Shown) {
            element = e
            link = e.link
            host = e.layoutParent.map(ObjectIdentifier.init)
            center = Track(CGPoint(x: look.frame.midX, y: look.frame.midY))
            size = Track(look.frame.size)
            padding = Track(look.padding)
            opacity = Track(look.opacity)
            turn = Track(look.turn)
            radii = Track(look.radii)
            fill = Track(look.fill)
            border = Track(look.border)
            edge = Track(look.edge)
        }

        func aim(_ look: Shown, _ curve: LoomCurve, at time: Double) {
            _ = center.aim(CGPoint(x: look.frame.midX, y: look.frame.midY), curve, at: time)
            _ = size.aim(look.frame.size, curve, at: time)
            _ = opacity.aim(look.opacity, curve, at: time)
            _ = radii.aim(look.radii, curve, at: time)
        }

        var running: Bool {
            center.running || size.running || padding.running || opacity.running || turn.running || radii.running || fill.running || border.running || edge.running
        }
    }

    private let nodes: Set<Int32>
    private var motions: [ObjectIdentifier: Motion] = [:]
    private var passing: [ObjectIdentifier: Motion] = [:]
    private var offsets: [ObjectIdentifier: CGPoint] = [:]
    private var lastOffsets: [ObjectIdentifier: CGPoint] = [:]
    private var paint = 0
    private var time = 0.0
    private(set) var still = false
    private var size = CGSize.zero
    var carried = false
    var shift = CGPoint.zero
    weak var reordered: Element?
    var update: LoomAnimatedUpdate?

    init(_ document: Document) {
        nodes = Set(document.nodes.indices.lazy.filter { document.nodes[$0].props.contains { [.animation, .colorAnimation, .matchedGeometry].contains($0.key) } }.map(Int32.init))
    }

    func covers(_ e: Element) -> Bool { declares(e) || !passing.isEmpty && passing[ObjectIdentifier(e)] != nil }

    func follows(_ e: Element) -> Bool { motion(of: e) != nil }

    private func declares(_ e: Element) -> Bool { !nodes.isEmpty && nodes.contains(e.node) }

    private func motion(of e: Element) -> Motion? {
        guard let motion = declares(e) ? motions[ObjectIdentifier(e)] : passing[ObjectIdentifier(e)],
              motion.element === e, motion.link === e.link, motion.host == e.layoutParent.map(ObjectIdentifier.init) else { return nil }
        return motion
    }

    func begin(at time: Double, size: CGSize) {
        if !motions.isEmpty { motions = motions.filter { $0.value.paint == paint } }
        if !passing.isEmpty { passing = passing.filter { $0.value.paint == paint } }
        paint += 1
        still = size != self.size
        self.time = time
        self.size = size
        carried = false
        shift = .zero
        guard !nodes.isEmpty else { return }
        swap(&offsets, &lastOffsets)
        offsets.removeAll(keepingCapacity: true)
    }

    func moves(_ e: Element) -> Bool { motion(of: e).map { $0.center.running || $0.size.running } ?? false }

    func scrolled(_ e: Element) -> Bool {
        guard !nodes.isEmpty else { return false }
        let id = ObjectIdentifier(e)
        offsets[id] = e.scrollOffset
        return lastOffsets[id].map { $0 != e.scrollOffset } ?? false
    }

    func place(_ e: Element, _ look: Shown, from start: Shown, _ curve: LoomCurve) {
        let motion = Motion(e, start)
        motion.aim(look, curve, at: time)
        motion.paint = paint
        motions[ObjectIdentifier(e)] = motion
    }

    func shown(_ e: Element, _ look: Shown) -> (look: Shown, running: Bool) {
        let id = ObjectIdentifier(e), s = e.style, look = s.matchedGeometry.isEmpty ? look : look.withCorners(of: e)
        guard let motion = motion(of: e) else {
            let made = Motion(e, look)
            made.paint = paint
            if declares(e) { motions[id] = made } else { passing[id] = made }
            return (look, false)
        }
        motion.paint = paint
        let own = s.animation <= 0 ? nil : s.animationCurve ?? LoomCurve(kind: .timing("default"), duration: s.animation, delay: 0)
        let geometry = still ? nil : own ?? update?.curve, curve = still ? nil : own ?? (update?.animatesEverything == true ? update?.curve : nil)
        let recolor = still ? nil : s.colorCurve ?? curve
        let center = CGPoint(x: look.frame.midX, y: look.frame.midY)
        let slides = reordered != nil && e.layoutParent === reordered
        if slides || update == nil && carried && (e.layoutParentKind == .list || e.layoutParentKind == .hlist) {
            motion.center.carry(to: center)
        } else if shift != .zero, update?.holdsRows(e) == false {
            motion.center.carry(by: shift)
        }
        let state = look.fill.state || motion.fill.target.state
        let hover = still || s.animation <= 0 ? nil : LoomCurve(kind: .timing("easeOut"), duration: s.animation, delay: 0)
        var out = look
        let size = motion.size.aim(look.frame.size, geometry, at: time), middle = motion.center.aim(center, geometry, at: time)
        if motion.size.running || motion.center.running {
            out.frame = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        }
        out.padding = motion.padding.aim(look.padding, curve, at: time)
        out.opacity = max(0, min(1, motion.opacity.aim(look.opacity, curve, at: time)))
        out.turn = motion.turn.aim(look.turn, curve, at: time)
        out.radii = motion.radii.aim(look.radii, curve, at: time)
        out.fill = motion.fill.aim(look.fill, state ? hover : recolor, at: time)
        out.border = max(0, motion.border.aim(look.border, curve, at: time))
        out.edge = motion.edge.aim(look.edge, recolor, at: time)
        let running = motion.running
        if !running, !declares(e) { passing[id] = nil }
        return (out, running)
    }
}
