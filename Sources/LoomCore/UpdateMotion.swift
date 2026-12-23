import Foundation
import LoomCoreAnimation

public struct LoomAnimatedUpdate {
    public fileprivate(set) var curve: LoomCurve
    public fileprivate(set) var animatesEverything: Bool
    fileprivate var shifts: [ObjectIdentifier: CGPoint] = [:]
    fileprivate var holders: Set<ObjectIdentifier> = []

    public func shift(in scroll: Element) -> CGPoint { shifts[ObjectIdentifier(scroll)] ?? .zero }

    public func holdsRows(_ element: Element) -> Bool { holders.contains(ObjectIdentifier(element)) }
}

final class LayoutTrace {
    private(set) var frames: [ObjectIdentifier: CGRect] = [:]
    private(set) var choices: [ObjectIdentifier: Int] = [:]
    private(set) var offsets: [(scroll: Element, offset: CGPoint)] = []
    private var fields: [(field: Element, height: CGFloat)] = []

    var resizedFields: Bool { fields.contains { $0.field.frame.height != $0.height } }

    func moves(_ e: Element) {
        guard e.frame != .zero || e.renderObject != nil else { return }
        if frames[ObjectIdentifier(e)] == nil { frames[ObjectIdentifier(e)] = e.frame }
        if e.kind == .textField, e.frame != .zero, !fields.contains(where: { $0.field === e }) { fields.append((e, e.frame.height)) }
    }

    func scrolls(_ e: Element) {
        if e.kind.isScroll, !e.isPager, !offsets.contains(where: { $0.scroll === e }) { offsets.append((e, e.scrollOffset)) }
    }

    func chooses(_ e: Element) {
        if choices[ObjectIdentifier(e)] == nil { choices[ObjectIdentifier(e)] = e.fitsChoice }
    }

    func layoutStarts() {
        offsets.removeAll(keepingCapacity: true)
        fields.removeAll(keepingCapacity: true)
    }

    func forget() {
        frames.removeAll(keepingCapacity: true)
        choices.removeAll(keepingCapacity: true)
        layoutStarts()
    }
}

public final class LoomUpdateMotion {
    public var structuralAnimation: Double
    public var keep: ((Element) -> Void)?
    public var drawnStyle: ((Element) -> Style?)?
    public let answersChanges: Bool
    let trace = LayoutTrace()
    private var explicit = (duration: 0.0, curve: LoomCurve?.none)
    private var restructured = false
    private var needsLayout = false
    private var isKept = false
    private var update: LoomAnimatedUpdate?
    private var shifts: [ObjectIdentifier: CGPoint] = [:]
    private var holders: Set<ObjectIdentifier> = []
    private var realized: Set<ObjectIdentifier> = []

    public init(_ document: Document) {
        func animates(_ ops: [ActionOp]) -> Bool {
            ops.contains {
                switch $0 {
                case .animate: true
                case let .ifElse(_, then, otherwise): animates(then) || animates(otherwise)
                default: false
                }
            }
        }
        answersChanges = document.nodes.contains { $0.props.contains { $0.key == .onChangeOf } } && document.actions.contains { animates($0.ops) }
        structuralAnimation = max(0, document.meta["structuralAnimation"]?.asFiniteDouble ?? 0)
    }

    public func take() -> LoomAnimatedUpdate? {
        defer {
            (update, isKept, needsLayout) = (nil, false, false)
            shifts.removeAll(keepingCapacity: true)
            holders.removeAll(keepingCapacity: true)
            realized.removeAll(keepingCapacity: true)
            trace.forget()
        }
        guard var update else { return nil }
        (update.shifts, update.holders) = (shifts, holders)
        return update
    }

    func updateStarts(_ runtime: LoomRuntime) {
        if runtime.animatesNextFlush { keepPlaces(under: runtime.root) }
    }

    func noteRealized(_ row: Element) {
        if structuralAnimation > 0 || answersChanges { realized.insert(ObjectIdentifier(row)) }
    }

    private func keepPlaces(under root: Element) {
        guard !isKept else { return }
        isKept = true
        func visit(_ e: Element) {
            let id = ObjectIdentifier(e), now = (e.frame, e.storedStyle, e.fitsChoice)
            if let frame = trace.frames[id] { e.frame = frame }
            if let choice = trace.choices[id] { e.fitsChoice = choice }
            if let style = drawnStyle?(e) { e.storedStyle = style }
            defer { (e.frame, e.storedStyle, e.fitsChoice) = now }
            guard !e.style.hidden, !e.isInactiveAlternative, !realized.contains(id) else { return }
            if !e.kind.isTransparent { keep?(e) }
            for child in e.children { visit(child) }
        }
        visit(root)
    }

    func note(_ result: UpdateResult, restructured: Bool) {
        self.restructured = self.restructured || restructured
        needsLayout = needsLayout || result.needsLayout
        if result.animation > 0 { explicit = (max(explicit.duration, result.animation), result.animationCurve ?? explicit.curve) }
    }

    func layoutStarts(_ engine: LayoutEngine) {
        guard isKept || explicit.duration > 0 || answersChanges || structuralAnimation > 0 && needsLayout else { return }
        trace.layoutStarts()
        engine.trace = trace
        engine.rowsResized = false
    }

    func layoutEnded(_ runtime: LoomRuntime, _ engine: LayoutEngine) -> Double {
        let explicit = explicit, restructured = restructured
        self.explicit = (0, nil)
        self.restructured = false
        guard engine.trace != nil else { return 0 }
        engine.trace = nil
        for (scroll, before) in trace.offsets where scroll.scrollOffset != before {
            let known = shifts[ObjectIdentifier(scroll)] ?? .zero, now = scroll.scrollOffset
            shifts[ObjectIdentifier(scroll)] = CGPoint(x: known.x + now.x - before.x, y: known.y + now.y - before.y)
        }
        let isStructural = needsLayout && (restructured || engine.rowsResized || trace.resizedFields)
        let structural = explicit.duration > 0 || !isStructural ? 0 : structuralAnimation
        let duration = max(explicit.duration, structural)
        if duration > 0 { keepPlaces(under: runtime.root) }
        if explicit.duration > 0 || duration > 0 && update == nil {
            update = LoomAnimatedUpdate(curve: explicit.curve ?? LoomCurve(kind: .timing("easeOut"), duration: duration, delay: 0), animatesEverything: explicit.duration > 0)
        }
        if update != nil, !shifts.isEmpty { noteHolders(runtime) }
        return structural
    }

    private func noteHolders(_ runtime: LoomRuntime) {
        for rows in runtime.lazyForEaches {
            var node = rows.layoutParent
            while let current = node, !current.kind.isScroll {
                holders.insert(ObjectIdentifier(current))
                node = current.layoutParent
            }
        }
    }
}
