import Foundation
import LoomCore

struct GlideOwner {
    enum Kind { case scroll, action, field, screen }

    let kind: Kind
    private(set) weak var element: Element?
    private(set) weak var field: Field?
    private(set) weak var screen: Screen?

    init(_ element: Element, _ kind: Kind) { (self.element, self.kind) = (element, kind) }

    init(screen: Screen) { (self.screen, kind) = (screen, .screen) }

    init?(of id: String?, in elements: [String: Element], field: Field?) {
        if let field {
            (self.field, kind) = (field, .field)
        } else if let e = id.flatMap({ elements[$0] }), !e.isPager {
            (element, kind) = (e, .scroll)
        } else {
            return nil
        }
    }

    static func step(_ offset: Double, _ limit: Double, by delta: Double) -> (offset: Double, moves: Bool) {
        let wanted = offset - delta, reached = min(max(0, wanted), max(0, limit))
        return (reached, abs(wanted - reached) <= 1e-6)
    }
}

struct PageSwipe {
    private(set) weak var pager: Element?
    let width: CGFloat
    var samples: [LoomPagingState.Sample] = []
    var cancel: () -> Void = {}

    init(_ pager: Element, width: CGFloat) { (self.pager, self.width) = (pager, width) }
}

extension Screen {
    func liftScroll() -> Bool {
        if nested.values.contains(where: { $0.lift() }) { return true }
        let pages = Array(pageSwipes.keys), still = glideOwner != nil && reducesMotion
        for id in pages { settlePage(id) }
        #if os(macOS)
        if !pages.isEmpty { scrollRouter.claim(at: clock.now) }
        #else
        scrollRouter.reset()
        #endif
        if still { glideOwner = nil }
        return still || !pages.isEmpty
    }

    func glide(_ p: CGPoint, dx: Double, dy: Double) -> Bool {
        let moves = moveGlide(p, dx: dx, dy: dy)
        if !moves { glideOwner = nil }
        return moves
    }

    func performScroll(_ action: Int32, on e: Element, at local: CGPoint, dx: Double, dy: Double, precise: Bool, momentum: Bool = false) {
        runtime.perform(action: action, on: e, arguments: [
            .double(dx), .double(dy), .string(momentum ? "" : "changed"), .bool(momentum), .double(Double(local.x)), .double(Double(local.y)),
            .double(clock.now), .bool(precise), Self.modifiers(0), .bool(false), .string(momentum ? "changed" : ""),
        ])
    }

    private func moveGlide(_ p: CGPoint, dx: Double, dy: Double) -> Bool {
        guard let owner = glideOwner, painter.menu == nil else { return false }
        tooltips.dismiss()
        if owner.kind == .screen { return owner.screen.map { $0.glide($0.local(p), dx: dx, dy: dy) } ?? false }
        if owner.kind == .field {
            guard let field = owner.field, field === painter.field, let e = field.element else { return false }
            let limit = FieldLayout(e, type, field: field, texts: painter.texts).overflow, step = GlideOwner.step(min(field.scroll, limit), limit, by: dy)
            field.scroll = step.offset
            hoverAfterScroll(p)
            return step.moves
        }
        guard let e = owner.element, e.parent != nil || e === runtime.root, !e.style.hidden else { return false }
        if owner.kind == .action {
            guard let action = e.style.onScroll, !e.style.disabled, let local = window(e).inverse?.apply(p) else { return false }
            performScroll(action, on: e, at: local, dx: dx, dy: dy, precise: true, momentum: true)
            hoverAfterScroll(p)
            return true
        }
        let vertical = e.kind == .scroll, wheel = !vertical && !e.style.stripWheel && dy != 0, delta = vertical || wheel ? dy : dx
        let limit = vertical ? e.maxScrollOffset : e.contentSize.width - e.frame.width
        let step = GlideOwner.step(Double(vertical ? e.scrollOffset.y : e.scrollOffset.x), Double(limit), by: delta)
        apply(ScrollStep(targetID: "", axis: vertical ? .vertical : .horizontal, newOffset: step.offset, consumed: 0), to: e)
        hoverAfterScroll(p)
        return step.moves
    }

    func swipe(_ pager: Element, to x: CGFloat) {
        let width = pager.frame.width - pager.style.padding.horizontal
        guard width > 0 else { return }
        let selected = pager.selectedPage, id = ObjectIdentifier(pager)
        let delta = x - LayoutEngine.pagerRest(pager, page: selected, width: width)
        let offset = max(-width, min(width, pager.rightToLeft ? delta : -delta))
        var swipe = pageSwipes[id] ?? PageSwipe(pager, width: width)
        swipe.cancel()
        swipe.samples.append(LoomPagingState.Sample(timestamp: clock.now, delta: Double(offset - pager.pagerOffset)))
        swipe.samples.removeAll { clock.now - $0.timestamp > LoomPagingState.velocityWindow }
        swipe.cancel = clock.schedule(scrollRouter.gestureTimeout) { [weak self] in self?.settlePage(id) }
        pageSwipes[id] = swipe
        pager.pagerOffset = offset
        pager.pagerKeep = offset > 0 ? selected - 1 : offset < 0 ? selected + 1 : -1
        pager.scrollOffset.x = LayoutEngine.pagerScroll(pager, page: selected, offset: offset, width: width)
        firePage(pager, position: CGFloat(selected) - offset / width, animated: false)
    }

    private func settlePage(_ id: ObjectIdentifier) {
        guard let swipe = pageSwipes.removeValue(forKey: id) else { return }
        swipe.cancel()
        guard let pager = swipe.pager, pager.parent != nil || pager === runtime.root else { return }
        let selected = pager.selectedPage, velocity = LoomPagingState.velocity(at: clock.now, samples: swipe.samples)
        let target = max(0, min(pager.pageCount - 1, LoomPagingState.target(selected: selected, offset: Double(pager.pagerOffset), width: Double(swipe.width), velocity: velocity)))
        pager.pagerOffset = 0
        pager.scrollOffset.x = LayoutEngine.pagerRest(pager, page: selected, width: swipe.width)
        if target != selected {
            if pager.style.binding != nil {
                runtime.writeBinding(pager, .int(target))
            } else if let action = pager.style.onChange {
                runtime.perform(action: action, on: pager, arguments: [.int(target)], directInput: true)
            }
            relayout()
        }
        firePage(pager, position: CGFloat(pager.selectedPage), animated: true)
    }
}
