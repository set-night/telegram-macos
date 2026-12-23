import CLoomHost
import Foundation
import LoomCore
import LoomGeometry

struct Ripples {
    struct Wave {
        fileprivate(set) weak var element: Element?
        let center: CGPoint
        let reach: Double
        fileprivate let start: Double
        fileprivate var end: Double?

        func radius(at time: Double) -> Double { reach * Ripples.curve.value(at: (time - start) / LoomRippleGeometry.growDuration) }

        func opacity(at time: Double) -> Double { end.map { 1 - min(1, max(0, (time - $0) / LoomRippleGeometry.fadeDuration)) } ?? 1 }

        func isMoving(at time: Double) -> Bool { end != nil || time - start < LoomRippleGeometry.growDuration }
    }

    private static let curve: LoomTimingCurve = {
        let points = LoomRippleGeometry.growControlPoints
        return LoomTimingCurve(.bezier(points.0, points.1, points.2, points.3))
    }()

    private(set) weak var target: Element?
    private var waves: [Wave] = []

    mutating func begin(_ e: Element, at p: CGPoint, time: Double) {
        end(at: time)
        guard e.style.ripple != nil, !e.style.disabled, e.kind != .toggle,
              let wave = LoomRippleGeometry.waveFrame(from: LoomPoint(x: p.x, y: p.y), in: LoomRect(x: 0, y: 0, width: e.frame.width, height: e.frame.height)) else { return }
        target = e
        waves.append(Wave(element: e, center: p, reach: Double(wave.width / 2), start: time))
    }

    mutating func end(at time: Double) {
        target = nil
        for i in waves.indices where waves[i].end == nil { waves[i].end = time }
    }

    mutating func removeSettled(at time: Double) {
        waves.removeAll { $0.element == nil || $0.opacity(at: time) == 0 }
    }

    func current(_ e: Element) -> [Wave] { waves.isEmpty ? [] : waves.filter { $0.element === e } }
}

enum ConvexShape {
    private static func turn(_ center: CGPoint, _ radius: Double, from start: Double, by angle: Double) -> [CGPoint] {
        guard radius > 0 else { return [center] }
        let steps = max(3, Int((angle / (2 * acos(max(0, 1 - 0.05 / max(radius, 0.1))))).rounded(.up)))
        return (0...steps).map { i in
            let a = start + angle * Double(i) / Double(steps)
            return CGPoint(x: Double(center.x) + radius * cos(a), y: Double(center.y) + radius * sin(a))
        }
    }

    static func circle(_ center: CGPoint, _ radius: Double) -> [CGPoint] { Array(turn(center, radius, from: 0, by: 2 * .pi).dropLast()) }

    static func rectangle(_ r: CGRect, _ radii: Radii) -> [CGPoint] {
        let x0 = Double(r.minX), y0 = Double(r.minY), x1 = Double(r.maxX), y1 = Double(r.maxY)
        return turn(CGPoint(x: x0 + radii.tl, y: y0 + radii.tl), radii.tl, from: .pi, by: .pi / 2)
            + turn(CGPoint(x: x1 - radii.tr, y: y0 + radii.tr), radii.tr, from: -.pi / 2, by: .pi / 2)
            + turn(CGPoint(x: x1 - radii.br, y: y1 - radii.br), radii.br, from: 0, by: .pi / 2)
            + turn(CGPoint(x: x0 + radii.bl, y: y1 - radii.bl), radii.bl, from: .pi / 2, by: .pi / 2)
    }

    static func intersection(_ shape: [CGPoint], _ clip: [CGPoint]) -> [CGPoint] {
        var result = shape
        for i in clip.indices {
            let a = clip[i], b = clip[(i + 1) % clip.count], old = result
            guard a != b, !old.isEmpty else { continue }
            func side(_ p: CGPoint) -> CGFloat { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
            result = []
            var last = old[old.count - 1], before = side(last)
            for p in old {
                let now = side(p)
                if (now >= 0) != (before >= 0) {
                    let k = before / (before - now)
                    result.append(CGPoint(x: last.x + (p.x - last.x) * k, y: last.y + (p.y - last.y) * k))
                }
                if now >= 0 { result.append(p) }
                (last, before) = (p, now)
            }
        }
        return result
    }
}

extension Canvas {
    func circle(_ center: CGPoint, _ radius: Double, in rect: CGRect, _ radii: Radii, _ ink: Ink) {
        guard radius > 0, ink.a > 0, alpha > 0, rect.width > 0, rect.height > 0 else { return }
        let farthest = hypot(max(center.x - rect.minX, rect.maxX - center.x), max(center.y - rect.minY, rect.maxY - center.y))
        if radius >= Double(farthest) - 0.01 { return fill(rect, radii, ink) }
        guard mask == nil else { return }
        if slants {
            let wave = Contour.arc(Spot(Double(center.x), Double(center.y)), radius, from: 0, by: 2 * .pi, scale: t.stretch).map(t.at)
            return paint([Contour.cut(wave, by: outlined(rect, radii))], ink)
        }
        var flat = self, shape = ConvexShape.circle(center, radius)
        if t.isStraight {
            flat.t = Affine()
            shape = ConvexShape.intersection(ConvexShape.circle(t.apply(center), radius * t.magnitude), ConvexShape.rectangle(t.area(rect).rect, radii.map { $0 * t.magnitude }))
            for clip in clips { shape = ConvexShape.intersection(shape, ConvexShape.rectangle(points(clip.rect).rect, clip.radii.map { $0 / scale })) }
        } else {
            shape = ConvexShape.intersection(shape, ConvexShape.rectangle(rect, radii))
        }
        guard shape.count > 2 else { return }
        loom_path_begin()
        flat.move(shape[0].x.native, shape[0].y.native)
        for p in shape.dropFirst() { flat.line(p.x.native, p.y.native) }
        loom_path_close()
        loom_path_fill(ink.faded(alpha).packed, false)
    }
}
