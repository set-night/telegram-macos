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
}

extension Look {
    var paints: Bool {
        switch surface {
        case .none: draws
        case let .plain(ink, border, _): draws || border > 0 || (ink?.a ?? 0) > 0
        case .custom: true
        }
    }
}

extension Affine {
    func pinned(_ child: Element, in parent: Element) -> Affine {
        guard let pin = PinnedRow(parent), pin.row === child else { return self }
        return then(.translation(0, Double(pin.dy)))
    }
}
