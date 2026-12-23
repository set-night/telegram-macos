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

    static var beep: () -> Void = {
        #if os(Windows)
        loom_sound_beep()
        #endif
    }

    var requests: [Request] = []
    private var motions: [Motion] = []

    var isEmpty: Bool { motions.isEmpty }

    static func offset(after time: Double) -> Double? {
        guard time < duration else { return nil }
        let way = max(0, time / step).truncatingRemainder(dividingBy: 2)
        return reach * (way < 1 ? 2 * way - 1 : 3 - 2 * way)
    }

    mutating func begin(_ e: Element, cell: Int? = nil, at time: Double) {
        motions.removeAll { $0.element === e && $0.cell == cell }
        motions.append(Motion(element: e, cell: cell, start: time))
    }

    mutating func removeSettled(at time: Double) {
        guard !motions.isEmpty else { return }
        motions.removeAll { $0.element == nil || Self.offset(after: time - $0.start) == nil }
    }

    func offset(_ e: Element, cell: Int? = nil, at time: Double) -> Double? {
        guard !motions.isEmpty, let motion = motions.first(where: { $0.element === e && $0.cell == cell }) else { return nil }
        return Self.offset(after: time - motion.start)
    }
}

extension Painter {
    func shake(_ e: Element, cell: Int? = nil, along t: Affine) -> Affine? {
        guard let offset = shakes.offset(e, cell: cell, at: time) else { return nil }
        again(1.0 / 60)
        let from = t.apply(0, 0), to = t.apply(offset, 0)
        return .translation(to.x - from.x, to.y - from.y)
    }
}

extension Screen {
    func shake(_ request: Shakes.Request) {
        painter.shakes.requests.append(request)
        if !request.silent { Shakes.beep() }
        loom_host_redraw()
    }

    func startShakes(in root: Element, at time: Double) {
        guard !painter.shakes.requests.isEmpty else { return }
        let requests = painter.shakes.requests
        painter.shakes.requests = []
        for request in requests {
            guard let e = Self.first(in: root, where: { $0.style.id == request.id }) else { continue }
            if request.whole {
                shakeWhole(e, at: time)
            } else {
                shake(Field.kinds.contains(e.kind) ? e : Self.first(in: e, where: { $0.kind == .textField || $0.kind == .searchField }) ?? e, silent: request.silent, at: time)
            }
        }
    }

    private func shakeWhole(_ e: Element, at time: Double) {
        guard e.kind.isTransparent else { return painter.shakes.begin(e, at: time) }
        e.children.forEach { shakeWhole($0, at: time) }
    }

    private func shake(_ e: Element, silent: Bool, at time: Double) {
        guard e.kind != .keyEntry else { return }
        guard silent, e.kind == .codeField else { return painter.shakes.begin(e, at: time) }
        let entered = painter.field.flatMap { $0.element === e ? $0.edit.text : nil } ?? painter.texts.text(e), empty = entered.count
        guard empty < Field.limit(e) else { return }
        if focus(on: e.style.id), let field = painter.field, field.element === e { field.edit.place(entered.utf16.count) }
        painter.shakes.begin(e, cell: empty, at: time)
    }

    private static func first(in e: Element, where matches: (Element) -> Bool) -> Element? {
        if matches(e) { return e }
        for child in e.children {
            if let found = first(in: child, where: matches) { return found }
        }
        return nil
    }
}
