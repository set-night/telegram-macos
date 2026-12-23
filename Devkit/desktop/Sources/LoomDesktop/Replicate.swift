import Foundation
import LoomCore

struct Replicas {
    static let most = 1000

    private let spec: LoomReplicateSpec

    init?(_ value: Value) {
        guard let spec = LoomReplicateSpec(value, limit: Self.most) else { return nil }
        self.spec = spec
    }

    func forEach(in size: CGSize, on canvas: Canvas, most: Int = Self.most, _ body: (Canvas, Double) -> Void) {
        let x = Double(size.width) / 2, y = Double(size.height) / 2, scale = Double(spec.scale)
        let step = Affine.scale(scale, scale).then(.rotation(Double(spec.rotation))).then(.translation(Double(spec.x), Double(spec.y)))
        var moved = Affine()
        for copy in 0..<min(spec.count, most) {
            let opacity = spec.opacity(copy)
            guard opacity > 0, moved.magnitude.isFinite, moved.magnitude > 0 else { return }
            var c = canvas
            c.t = Affine.translation(-x, -y).then(moved).then(.translation(x, y)).then(canvas.t)
            c.alpha *= opacity
            body(c, Double(copy) * spec.delay)
            moved = moved.then(step)
        }
    }
}

extension Painter {
    func replicate(_ copies: Replicas, _ e: Element, _ canvas: Canvas, _ visible: Area, _ body: (Canvas) -> Void) {
        let (outer, wasStill) = (lag, stillCopies), bounds = CGRect(origin: .zero, size: e.frame.size), reach = Double(max(60, bounds.width, bounds.height))
        stillCopies = reducesMotion
        copies.forEach(in: bounds.size, on: canvas, most: mostCopies) { canvas, delay in
            lag = reducesMotion ? outer : outer + delay
            let asked = wake
            body(canvas)
            if !canvas.t.area(bounds).touches(visible, within: reach * canvas.t.magnitude) { wake = asked }
        }
        (lag, stillCopies) = (outer, wasStill)
    }
}
