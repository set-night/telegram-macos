import Foundation
import LoomCore
import LoomGeometry

extension LoomTransform3D: Blended {
    init?(matrix value: Value) {
        guard let list = value.asList ?? (value.fields?["matrix"] ?? value.fields?["value"])?.asList else { return nil }
        let n = list.map { CGFloat($0.asDouble ?? 0) }
        guard n.allSatisfy(\.isFinite) else { return nil }
        switch n.count {
        case 6: self.init(m11: n[0], m12: n[1], m13: 0, m14: 0, m21: n[2], m22: n[3], m23: 0, m24: 0, m31: 0, m32: 0, m33: 1, m34: 0, m41: n[4], m42: n[5], m43: 0, m44: 1)
        case 16: self.init(m11: n[0], m12: n[1], m13: n[2], m14: n[3], m21: n[4], m22: n[5], m23: n[6], m24: n[7], m31: n[8], m32: n[9], m33: n[10], m34: n[11], m41: n[12], m42: n[13], m43: n[14], m44: n[15])
        default: return nil
        }
    }

    func blended(_ to: LoomTransform3D, _ t: Double) -> LoomTransform3D {
        func mix(_ part: KeyPath<LoomTransform3D, CGFloat>) -> CGFloat { CGFloat(Double(self[keyPath: part]).blended(Double(to[keyPath: part]), t)) }
        return LoomTransform3D(m11: mix(\.m11), m12: mix(\.m12), m13: mix(\.m13), m14: mix(\.m14), m21: mix(\.m21), m22: mix(\.m22), m23: mix(\.m23), m24: mix(\.m24),
                               m31: mix(\.m31), m32: mix(\.m32), m33: mix(\.m33), m34: mix(\.m34), m41: mix(\.m41), m42: mix(\.m42), m43: mix(\.m43), m44: mix(\.m44))
    }

    var isFlat: Bool { m14 == 0 && m24 == 0 && m44 > 0 }

    func pose(_ size: CGSize, anchor: CGPoint) -> Affine {
        guard isFlat else { return flat(size, anchor: anchor) }
        let x = Double(size.width * anchor.x), y = Double(size.height * anchor.y), k = Double(m44)
        let own = Affine(a: Double(m11) / k, b: Double(m12) / k, c: Double(m21) / k, d: Double(m22) / k, tx: Double(m41) / k, ty: Double(m42) / k)
        return Affine.translation(-x, -y).then(own).then(.translation(x, y))
    }

    func flat(_ size: CGSize, anchor: CGPoint, turns: Bool = true) -> Affine {
        let w = Double(size.width), h = Double(size.height), ax = w * Double(anchor.x), ay = h * Double(anchor.y)
        guard w > 0, h > 0 else { return .translation(Double(m41), Double(m42)) }
        var corners: [(x: Double, y: Double)] = []
        for (x, y) in [(-ax, -ay), (w - ax, -ay), (-ax, h - ay), (w - ax, h - ay)] {
            let k = x * Double(m14) + y * Double(m24) + Double(m44)
            guard k > 0 else { return .scale(0, 0) }
            corners.append(((x * Double(m11) + y * Double(m21) + Double(m41)) / k, (x * Double(m12) + y * Double(m22) + Double(m42)) / k))
        }
        let (a, b, c, d) = (corners[0], corners[1], corners[2], corners[3])
        let near = Affine(a: (b.x + d.x - a.x - c.x) / (2 * w), b: (b.y + d.y - a.y - c.y) / (2 * w), c: (c.x + d.x - a.x - b.x) / (2 * h), d: (c.y + d.y - a.y - b.y) / (2 * h))
        var out = near.withoutSlant(turning: !turns ? 0 : m14 == 0 && m24 == 0 ? nil : atan2(near.b, near.a))
        let x = w / 2, y = h / 2
        out.tx = (a.x + b.x + c.x + d.x) / 4 + ax - out.a * x - out.c * y
        out.ty = (a.y + b.y + c.y + d.y) / 4 + ay - out.b * x - out.d * y
        return out
    }
}

private extension Affine {
    func withoutSlant(turning known: Double?) -> Affine {
        let side = known == nil && a * d < b * c ? -1.0 : 1.0
        let turn = known ?? atan2(side * b - c, side * a + d)
        guard abs(turn) > 1e-6 else { return Affine(a: a, d: d) }
        let sine = sin(turn), cosine = cos(turn), across = a * cosine + b * sine, down = d * cosine - c * sine
        return Affine(a: across * cosine, b: across * sine, c: -down * sine, d: down * cosine)
    }
}
