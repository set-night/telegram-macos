import Foundation
import LoomCore

struct PinnedRow {
    let row: Element
    let dy: CGFloat

    init?(_ loop: Element) {
        guard loop.kind == .forEach, let pin = loop.pinnedHeader else { return nil }
        (row, dy) = pin
    }

    func canvas(_ canvas: Canvas) -> Canvas {
        var shifted = canvas
        shifted.t = canvas.t.moved(0, Double(dy))
        return shifted
    }

    func content(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y - dy) }

    func covers(_ p: CGPoint) -> Bool {
        let p = content(p)
        return row.layoutChildren.contains { !$0.style.hidden && $0.frame.contains(p) }
    }
}

extension Affine {
    func pinned(_ child: Element, in parent: Element) -> Affine {
        guard let pin = PinnedRow(parent), pin.row === child else { return self }
        return then(.translation(0, Double(pin.dy)))
    }
}
