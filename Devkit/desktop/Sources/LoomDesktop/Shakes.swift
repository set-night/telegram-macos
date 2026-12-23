import CLoomHost
import LoomCore

struct Shakes {
    struct Request {
        let id: String
        var whole = false
        var silent = false
    }

    private struct Motion {
        weak var element: Element?
        let cell: Int?
        let start: Double
    }

    static let reach = 3.0
    static let step = 0.04
    static let duration = 8 * step
    static var beep: () -> Void = {}

    var requests: [Request] = []
    private var motions: [Motion] = []

    var isEmpty: Bool { motions.isEmpty }

    static func offset(after time: Double) -> Double? {
        guard time < duration else { return nil }
        let steps = max(0, time / step).truncatingRemainder(dividingBy: 2)
        return reach * (steps < 1 ? 2 * steps - 1 : 3 - 2 * steps)
    }

    mutating func begin(_ e: Element, cell: Int? = nil, at time: Double) {
        motions.removeAll { $0.element === e && $0.cell == cell }
        motions.append(Motion(element: e, cell: cell, start: time))
    }

    mutating func removeSettled(at time: Double, reducesMotion: Bool) {
        guard !motions.isEmpty else { return }
        motions.removeAll { reducesMotion || $0.element == nil || Self.offset(after: time - $0.start) == nil }
    }

    func offset(_ e: Element, cell: Int? = nil, at time: Double) -> Double? {
        motions.first { $0.element === e && $0.cell == cell }.flatMap { Self.offset(after: time - $0.start) }
    }
}

extension Painter {
    func shaken(_ e: Element, cell: Int? = nil, _ canvas: Canvas) -> Canvas {
        guard let offset = shakes.offset(e, cell: cell, at: time) else { return canvas }
        again(1.0 / 60)
        var moved = canvas
        moved.t = canvas.t.moved(offset, 0)
        moved.aside.x += moved.t.tx - canvas.t.tx
        moved.aside.y += moved.t.ty - canvas.t.ty
        return moved
    }
}

extension Screen {
    static func implementShakes(in registry: LoomLibraries) {
        for (name, whole) in [("ui.shake", false), ("ui.shakeWhole", true)] where registry.function(name, kind: .action) != nil {
            registry.implementAction(name) { arguments, call in
                let silent = !whole && arguments.count > 1 && arguments[1].isTruthy
                (call.origin as? Screen)?.shake(Shakes.Request(id: arguments.first?.text ?? "", whole: whole, silent: silent))
            }
        }
    }

    private func shake(_ request: Shakes.Request) {
        painter.shakes.requests.append(request)
        if !request.silent { Shakes.beep() }
        loom_host_redraw()
    }

    func startShakes(in root: Element, at time: Double) {
        guard !painter.shakes.requests.isEmpty else { return }
        let requests = painter.shakes.requests
        painter.shakes.requests = []
        for request in requests {
            guard let e = Self.element(request.id, in: root) else { continue }
            if request.whole {
                shakeWhole(e, at: time)
            } else if let input = LoomInputLookup.input(at: e) {
                shake(input, silent: request.silent, at: time)
            } else {
                painter.shakes.begin(e, at: time)
            }
        }
    }

    private func shakeWhole(_ e: Element, at time: Double) {
        if e.kind.isTransparent { e.children.forEach { shakeWhole($0, at: time) } } else { painter.shakes.begin(e, at: time) }
    }

    private func shake(_ input: Element, silent: Bool, at time: Double) {
        switch input.kind {
        case .keyEntry, .searchField, .tokenField: return
        case .codeField where silent: shakeEmptyCell(of: input, at: time)
        default: painter.shakes.begin(input, at: time)
        }
    }

    private func shakeEmptyCell(of e: Element, at time: Double) {
        let held = painter.field.flatMap { $0.element === e ? $0 : nil }, entered = held?.edit.text ?? painter.texts.text(e), cell = entered.count
        guard cell < Field.limit(e) else { return }
        if focus(on: e.style.id), let field = painter.field, field.element === e, field.edit.caret != cell {
            field.edit.place(cell)
            onFieldSync?(field, false)
        }
        painter.shakes.begin(e, cell: cell, at: time)
    }

    private static func element(_ id: String, in e: Element) -> Element? {
        if e.style.id == id { return e }
        for child in e.children where e.hostsChosenAlternative(child) {
            if let found = element(id, in: child) { return found }
        }
        return nil
    }
}
