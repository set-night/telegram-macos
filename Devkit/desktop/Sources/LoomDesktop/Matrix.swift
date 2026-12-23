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

    func flat(_ size: CGSize, anchor: CGPoint, turns: Bool? = nil) -> Affine {
        let w = Double(size.width), h = Double(size.height), ax = w * Double(anchor.x), ay = h * Double(anchor.y)
        func project(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
            let k = max(0.01, x * Double(m14) + y * Double(m24) + Double(m44))
            return ((x * Double(m11) + y * Double(m21) + Double(m41)) / k, (x * Double(m12) + y * Double(m22) + Double(m42)) / k)
        }
        guard w > 0, h > 0 else { return .translation(Double(m41), Double(m42)) }
        let a = project(-ax, -ay), b = project(w - ax, -ay), c = project(-ax, h - ay), d = project(w - ax, h - ay)
        var out = Affine(a: (b.x + d.x - a.x - c.x) / (2 * w), b: (b.y + d.y - a.y - c.y) / (2 * w), c: (c.x + d.x - a.x - b.x) / (2 * h), d: (c.y + d.y - a.y - b.y) / (2 * h))
        if !(turns ?? (out.b * out.c < -1e-6)) {
            out.b = 0
            out.c = 0
        }
        let x = w / 2, y = h / 2
        out.tx = (a.x + b.x + c.x + d.x) / 4 + ax - out.a * x - out.c * y
        out.ty = (a.y + b.y + c.y + d.y) / 4 + ay - out.b * x - out.d * y
        return out
    }
}
