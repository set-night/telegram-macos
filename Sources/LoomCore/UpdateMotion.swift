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

public final class LoomUpdateMotion {
    private struct Kept {
        var scrolls: [(element: Element, offset: CGPoint)] = []
        var fields: [(element: Element, height: CGFloat)] = []
        var shifts: [ObjectIdentifier: CGPoint] = [:]
        var holders: Set<ObjectIdentifier> = []
    }

    public var structuralAnimation: Double
    public var keep: ((Element) -> Void)?
    private var kept: Kept?
    private var explicit = (duration: 0.0, curve: LoomCurve?.none)
    private var restructured = false
    private var needsLayout = false
    private var update: LoomAnimatedUpdate?
    private let answersChanges: Bool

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
        defer { (kept, update) = (nil, nil) }
        guard var update, let kept else { return nil }
        (update.shifts, update.holders) = (kept.shifts, kept.holders)
        return update
    }

    func updateStarts(_ runtime: LoomRuntime) {
        if runtime.animatesNextFlush || answersChanges && runtime.hasPendingChanges { capture(runtime.root) }
    }

    func capture(_ root: Element) {
        guard kept == nil else { return }
        var kept = Kept()
        func visit(_ e: Element) {
            guard !e.style.hidden, !e.isInactiveAlternative else { return }
            if e.kind.isScroll, !e.isPager { kept.scrolls.append((e, e.scrollOffset)) }
            if e.kind == .textField { kept.fields.append((e, e.frame.height)) }
            if !e.kind.isTransparent { keep?(e) }
            for child in e.children { visit(child) }
        }
        visit(root)
        self.kept = kept
    }

    func note(_ result: UpdateResult, restructured: Bool) {
        self.restructured = self.restructured || restructured
        needsLayout = needsLayout || result.needsLayout
        if result.animation > 0 { explicit = (max(explicit.duration, result.animation), result.animationCurve ?? explicit.curve) }
    }

    func layoutStarts(_ root: Element, _ engine: LayoutEngine) {
        if explicit.duration > 0 || structuralAnimation > 0 && needsLayout { capture(root) }
        guard var kept else { return }
        self.kept = nil
        for i in kept.scrolls.indices { kept.scrolls[i].offset = kept.scrolls[i].element.scrollOffset }
        self.kept = kept
        engine.rowsResized = false
    }

    func layoutEnded(_ runtime: LoomRuntime, _ engine: LayoutEngine) -> Double {
        let explicit = explicit, restructured = restructured
        self.explicit = (0, nil)
        self.restructured = false
        needsLayout = false
        guard var kept else { return 0 }
        self.kept = nil
        for (scroll, before) in kept.scrolls where scroll.scrollOffset != before {
            let known = kept.shifts[ObjectIdentifier(scroll)] ?? .zero, now = scroll.scrollOffset
            kept.shifts[ObjectIdentifier(scroll)] = CGPoint(x: known.x + now.x - before.x, y: known.y + now.y - before.y)
        }
        if !kept.shifts.isEmpty {
            for rows in runtime.lazyForEaches {
                var node = rows.layoutParent
                while let current = node, !current.kind.isScroll {
                    kept.holders.insert(ObjectIdentifier(current))
                    node = current.layoutParent
                }
            }
        }
        var grew = false
        for i in kept.fields.indices where kept.fields[i].element.frame.height != kept.fields[i].height {
            grew = true
            kept.fields[i].height = kept.fields[i].element.frame.height
        }
        self.kept = kept
        let structural = explicit.duration > 0 || !(restructured || engine.rowsResized || grew) ? 0 : structuralAnimation
        let duration = max(explicit.duration, structural)
        guard duration > 0 else { return 0 }
        if explicit.duration > 0 || update == nil {
            update = LoomAnimatedUpdate(curve: explicit.curve ?? LoomCurve(kind: .timing("easeOut"), duration: duration, delay: 0), animatesEverything: explicit.duration > 0)
        }
        return structural
    }
}
