import Foundation
import LoomCore

struct Replicas {
    static let most = 1000

    private let spec: LoomReplicateSpec

    init?(_ value: Value) {
        guard let spec = LoomReplicateSpec(value, limit: Self.most) else { return nil }
        self.spec = spec
    }

    func forEach(in size: CGSize, on canvas: Canvas, _ body: (Canvas, Double) -> Void) {
        let x = Double(size.width) / 2, y = Double(size.height) / 2, scale = Double(spec.scale)
        let step = Affine.scale(scale, scale).then(.rotation(Double(spec.rotation))).then(.translation(Double(spec.x), Double(spec.y)))
        var moved = Affine()
        for copy in 0..<spec.count {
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
    func replicate(_ copies: Replicas, _ e: Element, _ canvas: Canvas, _ body: (Canvas) -> Void) {
        let outer = lag, inCopy = drawsCopy
        copies.forEach(in: e.frame.size, on: canvas) { canvas, delay in
            lag = outer + delay
            body(canvas)
            drawsCopy = true
        }
        (lag, drawsCopy) = (outer, inCopy)
    }
}
