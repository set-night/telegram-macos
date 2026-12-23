import Foundation
import LoomCore

struct PinnedRow {
    let row: Element
    let dy: CGFloat

    init?(_ loop: Element) {
        guard loop.kind == .forEach else { return nil }
        self.init(loop, loop.pinnedHeader)
    }

    init?(_ loop: Element, _ pin: (row: Element, dy: CGFloat)?) {
        guard let pin else { return nil }
        var node = loop.parent
        while let parent = node, parent.kind.isTransparent {
            if parent.kind == .forEach { return nil }
            node = parent.parent
        }
        (row, dy) = pin
    }

    func canvas(_ canvas: Canvas) -> Canvas {
        var shifted = canvas
        shifted.t = canvas.t.moved(0, Double(dy))
        return shifted
    }

    func content(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y - dy) }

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
    func pin(of loop: Element) -> PinnedRow? { loop.kind == .forEach ? PinnedRow(loop, headers.pinnedHeader(of: loop)) : nil }

    func pins(in list: Element) -> [PinnedRow] {
        guard headers.mayPin(in: list) else { return [] }
        var found: [PinnedRow] = []
        func visit(_ e: Element) {
            for child in e.children where child.kind.isTransparent {
                if child.kind != .forEach { visit(child) } else if let pin = pin(of: child) { found.append(pin) }
            }
        }
        visit(list)
        return found
    }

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
