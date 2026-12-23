import CLoomHost
import Foundation
import LoomGeometry

struct Blend: Equatable {
    struct Around: Equatable {
        let center: CGPoint
        let size: CGSize
        let conic: Bool

        init?(_ g: Gradient, in rect: CGRect, _ t: Affine) {
            let center: CGPoint, size: CGSize
            if let conic = g.conic {
                center = CGPoint(x: rect.minX + conic.x * rect.width, y: rect.minY + conic.y * rect.height)
                size = rect.size
            } else if let radial = g.radial {
                center = radial.center
                size = radial.radius
            } else {
                return nil
            }
            guard size.width > 0, size.height > 0 else { return nil }
            self.center = t.apply(center)
            self.size = CGSize(width: Double(size.width) * t.a, height: Double(size.height) * t.d)
            conic = g.conic != nil
        }
    }

    static let modes = ["multiply", "screen", "overlay", "darken", "lighten", "colorDodge", "colorBurn", "softLight", "hardLight", "difference", "exclusion", "hue",
                        "saturation", "color", "luminosity", "linearBurn", "linearDodge", "subtract", "divide"]
    static let mostStops = 16
    private static let suffix = "BlendMode"

    let mode: UInt32
    let linear: Bool
    var around: Around?

    init?(_ name: String) {
        let animation = ["plusL": "linearDodge", "plusD": "linearBurn"][name] ?? (name.hasSuffix(Self.suffix) ? String(name.dropLast(Self.suffix.count)) : nil)
        guard let index = Self.modes.firstIndex(of: animation ?? name) else { return nil }
        mode = UInt32(index + 1)
        linear = animation == nil
    }

    static func cuts(_ name: String) -> Bool { name == "sourceOut" || name == "destinationOut" }

    func apply() {
        loom_blend(mode, linear)
        guard let around else { return }
        loom_blend_around(Float(around.center.x), Float(around.center.y), Float(around.size.width), Float(around.size.height), around.conic)
    }
}

extension Canvas {
    func mixing(_ g: Gradient, in rect: CGRect) -> (canvas: Canvas, gradient: Gradient)? {
        guard blend != nil, t.isStraight, g.stops.count <= Blend.mostStops, let around = Blend.Around(g, in: rect, t), loom_glass_supported() else { return nil }
        var canvas = self, placed = g
        canvas.blend?.around = around
        (placed.radial, placed.conic, placed.isPlaced) = (nil, nil, true)
        guard around.conic else { return (canvas, placed) }
        var low = 0.0
        for i in placed.stops.indices {
            low = max(low, min(1, placed.stops[i].at))
            placed.stops[i].at = low
        }
        return (canvas, placed)
    }
}
