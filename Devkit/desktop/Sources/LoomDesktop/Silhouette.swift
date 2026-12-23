import CLoomHost
import LoomCore
import LoomGeometry

struct Silhouette {
    let look: LoomSilhouette
    let reach: Float

    init?(_ e: Element, _ size: CGSize, _ canvas: inout Canvas, _ palette: Palette, _ trust: LoomTrust) {
        #if os(Android)
        return nil
        #else
        let value = e.style.alphaMorphology
        guard value != .null, let plan = AlphaMorphologyPlan(value: value, limit: AlphaMorphologyPlan.limit(blur: 200, trust: trust)) else { return nil }
        let t = canvas.t, ink = palette.ink(value.fields?["color"].flatMap { ColorRef($0) }, "white")
        let tint = plan.tintMatrix(alpha: CGFloat(ink.a * canvas.alpha))
        var look = LoomSilhouette()
        look.radius = Float(Double(plan.radius) * t.magnitude)
        look.blur = Float(Double(plan.blur) * t.magnitude)
        look.gain = Float(plan.threshold?.gain ?? 1)
        look.bias = Float(plan.threshold?.bias ?? 0)
        look.tint_gain = Float(tint.gain)
        look.tint_bias = Float(tint.bias)
        look.tint = ink.opaque(1).packed
        (look.a, look.b, look.c, look.d) = (Float(t.a), Float(t.b), Float(t.c), Float(t.d))
        (look.x, look.y) = (Float(t.tx), Float(t.ty))
        (look.width, look.height) = (Float(size.width), Float(size.height))
        self.look = look
        reach = abs(look.radius) + 3 * look.blur
        canvas.alpha = 1
        loom_silhouette_begin(reach)
        #endif
    }

    func finish() { _ = loom_silhouette_end(look) }
}
