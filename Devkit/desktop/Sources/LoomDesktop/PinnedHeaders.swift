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

    static func rows(of list: Element, in runtime: LoomRuntime) -> [PinnedRow] {
        guard list.kind == .list || list.kind == .grid else { return [] }
        return runtime.lazyForEaches.compactMap { $0.layoutParent === list ? PinnedRow($0) : nil }
    }

    static func shift(of e: Element) -> CGFloat {
        var child = e
        while let parent = child.parent, parent.kind.isTransparent {
            if let pin = PinnedRow(parent) { return pin.row === child ? pin.dy : 0 }
            child = parent
        }
        return 0
    }
}

extension Look {
    var fills: Bool {
        switch surface {
        case .none: false
        case let .plain(ink, border, _): border > 0 || (ink?.a ?? 0) > 0
        case .custom: true
        }
    }
}

extension Painter {
    func paints(_ e: Element, at p: CGPoint, in row: Element) -> Bool {
        let look = look(e)
        guard look.fills || look.draws else { return false }
        var node: Element? = e
        while let x = node, x !== row {
            if x.style.opacity <= 0.001 { return false }
            node = x.parent
        }
        return look.fills || e.kind != .text || type.placed(e).covers(p)
    }
}

extension Affine {
    func pinned(_ child: Element, in parent: Element) -> Affine {
        guard let pin = PinnedRow(parent), pin.row === child else { return self }
        return then(.translation(0, Double(pin.dy)))
    }
}
