import AppKit
import LoomCore

final class LoomLift {
    let host: LoomRaisedView
    var plate: CALayer { host.content }
    let content = CALayer()
    let shape = CAShapeLayer()

    init(host: LoomRaisedView) {
        self.host = host
        let still: [String: CAAction] = ["bounds": NSNull(), "position": NSNull(), "sublayers": NSNull(), "backgroundColor": NSNull(), "path": NSNull(), "mask": NSNull()]
        plate.anchorPoint = .zero
        plate.actions = still
        content.anchorPoint = .zero
        content.actions = still
        shape.anchorPoint = .zero
        shape.actions = still
        plate.addSublayer(content)
        plate.mask = shape
    }

    func move(to target: CGPoint, animation: CABasicAnimation?, key: String) {
        let offset = CGPoint(x: plate.position.x - target.x, y: plate.position.y - target.y)
        guard offset != .zero else { return }
        plate.position = target
        if let animation {
            animation.fromValue = NSValue(point: offset)
            animation.toValue = NSValue(point: .zero)
            animation.isAdditive = true
            plate.add(animation, forKey: key)
        }
        for view in host.subviews {
            view.setFrameOrigin(CGPoint(x: view.frame.minX - offset.x, y: view.frame.minY - offset.y))
            if let animation {
                if view.layer == nil { view.wantsLayer = true }
                view.layer?.add(animation, forKey: key)
            }
        }
    }

    var plateFrame: CGRect {
        get { plate.frame }
        set {
            if plate.frame != newValue { plate.frame = newValue }
            let inner = CGRect(origin: .zero, size: newValue.size)
            if content.frame != inner { content.frame = inner }
            if shape.frame != inner { shape.frame = inner }
        }
    }

}

final class LoomReorder: LoomReorderDrag {
    var holding: DispatchWorkItem?
    var lift: LoomLift?
    var gap: CALayer?
    weak var cardHost: CALayer?
    var liftColor: CGColor?
    var gapColor: CGColor?
    var shapeKey: (CGRect, CGFloat)?

    var slide: LoomCurve { hold ? LoomView.stripSlide : LoomView.reorderSlide }
}

extension LoomView {
    public var isReordering: Bool { reorder != nil }

    static let reorderSlide = LoomCurve(kind: .timing("default"), duration: 0.25, delay: 0)
    static let reorderDrop = 0.25
    static let reorderCorners = 0.18
    static let stripSlide = LoomCurve(kind: .timing("easeOut"), duration: 0.2, delay: 0)

    func reorderItem(at p: CGPoint) -> (forEach: Element, group: Element)? {
        guard let (e, _) = hit(runtime.root, p, { _ in true }) else { return nil }
        if let (control, _) = hit(runtime.root, p, isInteractive), [.toggle, .slider, .stepSlider, .textField].contains(control.kind) { return nil }
        return reorderItem(containing: e)
    }

    func reorderItem(containing e: Element) -> (forEach: Element, group: Element)? {
        e.reorderableRow.map { (forEach: $0.loop, group: $0.row) }
    }

    func reorderIndex(_ fe: Element, _ group: Element) -> Int? { fe.reorderIndex(of: group) }

    func moveRange(_ fe: Element, around index: Int) -> ClosedRange<Int>? { fe.movableRange(around: index) }

    func slotRect(_ group: Element) -> CGRect? {
        var r: CGRect?
        for c in group.layoutChildren {
            let f = frameInRoot(c)
            r = r.map { $0.union(f) } ?? f
        }
        return r
    }

    static func lineIsHorizontal(_ container: Element) -> Bool { container.rowLineIsHorizontal }

    func reorderMouseDown(_ p: CGPoint) {
        reorder?.holding?.cancel()
        reorder = nil
        guard let (fe, group) = reorderItem(at: p), let container = group.layoutChildren.first?.layoutParent, let rect = slotRect(group), let from = reorderIndex(fe, group), let range = moveRange(fe, around: from) else { return }
        let horizontal = LoomView.lineIsHorizontal(container)
        let hold = fe.style.hold
        let r = LoomReorder(forEach: fe, group: group, container: container, from: from, down: p, rowTop: horizontal ? rect.minX : rect.minY, rowBottom: horizontal ? rect.maxX : rect.maxY, horizontal: horizontal, hold: hold, grid: fe.isLazyGrid || container.kind == .grid && group.layoutChildren.count == 1, lazy: fe.isLazy)
        r.pointer = p
        r.range = range
        reorder = r
        guard hold else { return }
        let item = DispatchWorkItem { [weak self, weak r] in
            guard let self, let r, self.reorder === r, !r.active, !r.landing else { return }
            r.holding = nil
            guard r.holdStill(), self.beginReorder(r) else {
                self.reorder = nil
                return
            }
            self.cancelPressForReorder()
        }
        r.holding = item
        LoomView.scheduleLongPressWork(LoomView.longPressDelay, item)
    }

    func reorderMouseDragged(_ p: CGPoint) -> Bool {
        guard let r = reorder else { return false }
        switch r.drag(to: p) {
        case .ignored: return false
        case .lift:
            guard beginReorder(r) else {
                reorder = nil
                return false
            }
        case .follow:
            autoscrollReorder(r, p)
            followReorder(r, p)
            updateHole(r, p)
        }
        return true
    }

    func reorderMouseUp() -> Bool {
        guard let r = reorder else { return false }
        switch r.release() {
        case .landing: break
        case .drop: dropReorder(r)
        case .discarded:
            r.holding?.cancel()
            reorder = nil
            return false
        }
        return true
    }

    private func beginReorder(_ r: LoomReorder) -> Bool {
        guard let fe = r.forEach, let group = r.group, let container = r.container, let rect = slotRect(group) else { return false }
        if !r.lazy { r.slots = fe.rowSlots(in: container) }
        let lift = LoomLift(host: raisedLayerHost(forLift: true))
        lift.plateFrame = rect
        r.startOrigin = lift.plate.position
        r.lift = lift
        r.order = fe.displayOrder
        addSubview(lift.host)
        r.active = true
        renderer.lifted = group
        renderer.liftHost = lift.content
        touch(group)
        updateForReorder(animation: 0, curve: nil)
        return true
    }

    private func touch(_ group: Element) {
        group.touched = true
        group.forEachDescendant { $0.touched = true }
        var p = group.parent
        while let x = p { x.touched = true; p = x.parent }
    }

    private func placeLiftedNatives(_ r: LoomReorder) {
        guard let lift = r.lift, let group = r.group else { return }
        group.forEachDescendant { d in
            guard let control = nativeControl(for: d), let l = d.renderObject as? CALayer, l.superlayer != nil else { return }
            let v = control.view
            if v.superview !== lift.host { lift.host.addSubview(v) }
            let frame = control.frame(for: l.convert(l.bounds, to: lift.host.layer))
            if v.frame != frame { v.frame = frame }
        }
    }

    private func contentOrigin(_ container: Element) -> CGPoint {
        var o = frameInRoot(container).origin
        if container.kind.isScroll {
            o.x -= container.scrollOffset.x
            o.y -= container.scrollOffset.y
        }
        return o
    }

    private func followReorder(_ r: LoomReorder, _ p: CGPoint) {
        guard let lift = r.lift, let container = r.container else { return }
        let scroll = r.grid ? nil : container.reorderScroll(horizontal: r.horizontal)
        let start = scroll.map { r.horizontal ? frameInRoot($0).minX - $0.scrollOffset.x : frameInRoot($0).minY - $0.scrollOffset.y }
        guard let target = r.plateOrigin(from: lift.plate.position, pointer: p, contentStart: start) else { return }
        var spring: CASpringAnimation?
        if r.springsToPointer {
            let a = CASpringAnimation(keyPath: "position")
            a.mass = 3
            a.stiffness = 1000
            a.damping = 500
            a.duration = 0.5
            a.speed = Float(0.5 / 0.2)
            a.timingFunction = CAMediaTimingFunction(name: .linear)
            spring = a
        }
        lift.move(to: target, animation: spring, key: "loom.reorder.follow")
        r.followed = true
    }

    private func autoscrollReorder(_ r: LoomReorder, _ p: CGPoint) {
        guard let s = r.container?.reorderScroll(horizontal: r.horizontal) else { return }
        let step = r.scrollStep(p, in: frameInRoot(s))
        guard step != 0 else { return }
        if r.horizontal { scroll(s, byX: step) } else { scroll(s, by: step) }
    }

    private func updateHole(_ r: LoomReorder, _ p: CGPoint) {
        guard let fe = r.forEach, let group = r.group, let container = r.container else { return }
        let origin = contentOrigin(container)
        let point = CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        guard let wanted = fe.reorderTarget(at: point, moving: group, from: r.hole, slots: r.slots, in: container, grid: r.grid) else { return }
        let index = r.reachableHole(wanted) { runtime.realize(fe, row: $0)?.isMovableRow == true }
        guard index != r.hole, runtime.moveRow(fe, from: r.hole, to: index) else { return }
        r.hole = index
        r.order = fe.displayOrder
        r.sliding = true
        updateForReorder(animation: r.slide.duration, curve: r.slide)
        r.sliding = false
        guard let slot = r.group.flatMap({ slotRect($0) }) else { return }
        styleLift(r, slot: slot, animated: true)
        placeGap(r, slot: slot, animated: true)
    }

    private func dropReorder(_ r: LoomReorder) {
        guard let lift = r.lift, let group = r.group, let dest = slotRect(group) else {
            cancelReorder(revert: false)
            return
        }
        r.landing = true
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak r] in
            guard let self = self, let r = r, self.reorder === r else { return }
            self.landReorder(r, emit: true)
        }
        let a = CABasicAnimation(keyPath: "position")
        a.duration = r.hold ? LoomView.stripSlide.duration : LoomView.reorderDrop
        a.timingFunction = CAMediaTimingFunction(name: r.hold ? .easeOut : .default)
        lift.move(to: dest.origin, animation: a, key: "loom.reorder.drop")
        CATransaction.commit()
    }

    func landReorder(_ r: LoomReorder, emit: Bool) {
        reorder = nil
        renderer.lifted = nil
        renderer.liftHost = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        r.gap?.removeFromSuperlayer()
        r.gap = nil
        if let lift = r.lift {
            for v in lift.host.subviews {
                v.layer?.removeAnimation(forKey: "loom.reorder.follow")
                v.layer?.removeAnimation(forKey: "loom.reorder.drop")
                let f = convert(v.frame, from: lift.host)
                addSubview(v, positioned: .below, relativeTo: lift.host)
                v.frame = f
            }
        }
        if let group = r.group { touch(group) }
        CATransaction.commit()
        updateForReorder(animation: 0, curve: nil)
        r.lift?.host.removeFromSuperview()
        r.lift = nil
        guard emit, let fe = r.forEach, r.moved else { return }
        runtime.performMove(fe, from: r.from, to: r.hole)
    }

    func cancelReorder(revert: Bool) {
        guard let r = reorder else { return }
        guard r.active else {
            r.holding?.cancel()
            reorder = nil
            return
        }
        r.lift?.plate.removeAllAnimations()
        if revert, let fe = r.forEach, r.moved, runtime.moveRow(fe, from: r.hole, to: r.from) { r.hole = r.from }
        landReorder(r, emit: false)
    }

    func syncReorder() {
        guard let r = reorder else { return }
        if !r.landing, let group = r.group, isBusy(group) {
            cancelReorder(revert: true)
            return
        }
        guard r.active else { return }
        guard let fe = r.forEach, let group = r.group, group.parent === fe, reorderIndex(fe, group) == r.hole, fe.displayOrder == r.order else {
            cancelReorder(revert: false)
            return
        }
        if let lift = r.lift, lift.host.frame != bounds { lift.host.frame = bounds }
        placeLiftedNatives(r)
        guard !r.sliding, let slot = slotRect(group) else { return }
        refreshLiftStyle(r)
        styleLift(r, slot: slot, animated: false)
        placeGap(r, slot: slot, animated: false)
    }

    private func background(of e: Element?) -> (Element, CGColor)? {
        var p = e
        while let x = p {
            if let c = theme.colorOrNil(x.style.background) { return (x, c) }
            p = x.parent
        }
        return nil
    }

    private func refreshLiftStyle(_ r: LoomReorder) {
        guard r.fillsGap else {
            r.liftColor = nil
            r.cardHost = nil
            r.gapColor = nil
            r.clip = nil
            r.shapeKey = nil
            return
        }
        r.liftColor = background(of: r.container)?.1 ?? theme.color(nil, default: "background")
        if let (card, _) = background(of: r.container), let host = card.renderObject as? CALayer {
            r.cardHost = host
            r.gapColor = background(of: card.parent)?.1 ?? theme.color(nil, default: "background")
        } else {
            r.cardHost = nil
            r.gapColor = nil
        }
        r.clip = r.container?.roundedClip
        r.shapeKey = nil
    }

    private func styleLift(_ r: LoomReorder, slot: CGRect, animated: Bool) {
        guard let lift = r.lift else { return }
        let plate = lift.plate
        if plate.backgroundColor != r.liftColor { plate.backgroundColor = r.liftColor }
        let (key, radius) = r.clip.map { LoomReorderDrag.liftShape(card: frameInRoot($0), corner: $0.style.cornerRadius, slot: slot) } ?? (rect: .zero, radius: 0)
        if let old = r.shapeKey, old.0 == key, old.1 == radius, lift.shape.path != nil { return }
        r.shapeKey = (key, radius)
        let path = key == .zero ? CGPath(rect: plate.bounds, transform: nil) : CGPath(roundedRect: key, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if animated, let old = lift.shape.presentation()?.path ?? lift.shape.path, old != path {
            let a = CABasicAnimation(keyPath: "path")
            a.fromValue = old
            a.toValue = path
            a.duration = LoomView.reorderCorners
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            lift.shape.add(a, forKey: "loom.reorder.corners")
        }
        lift.shape.path = path
    }

    private func placeGap(_ r: LoomReorder, slot: CGRect, animated: Bool) {
        guard let host = r.cardHost, let color = r.gapColor else {
            r.gap?.removeFromSuperlayer()
            r.gap = nil
            return
        }
        let gap: CALayer
        if let g = r.gap, g.superlayer === host {
            gap = g
        } else {
            r.gap?.removeFromSuperlayer()
            gap = CALayer()
            gap.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull()]
            gap.anchorPoint = .zero
            host.insertSublayer(gap, at: 0)
            r.gap = gap
            renderer.reorderGap = gap
        }
        if gap.backgroundColor != color { gap.backgroundColor = color }
        let frame = host.convert(slot, from: content)
        let old = gap.frame
        guard old != frame else { return }
        gap.frame = frame
        if animated, old.size == frame.size {
            renderer.slideAdditively(gap, from: old.origin, to: frame.origin, curve: LoomView.reorderSlide)
        }
    }

    func moveActions(for e: Element) -> [NSAccessibilityCustomAction] {
        guard reorder == nil, let (fe, group) = reorderItem(containing: e), let index = reorderIndex(fe, group), let range = moveRange(fe, around: index) else { return [] }
        let horizontal = group.layoutChildren.first?.layoutParent.map(LoomView.lineIsHorizontal) ?? false
        return LoomReorderMove.available(at: index, in: range, horizontal: horizontal).map { move in
            NSAccessibilityCustomAction(name: move.title(runtime.environment?.localized(move.key) ?? move.key), handler: { [weak self, weak group] in
                guard let self = self, let group = group else { return false }
                return self.accessibilityMove(group, by: move.offset)
            })
        }
    }

    func accessibilityMove(_ group: Element, by offset: Int) -> Bool {
        guard reorder == nil, let fe = group.parent, fe.kind == .forEach, fe.style.onMove != nil, let from = reorderIndex(fe, group) else { return false }
        let to = from + offset
        guard let range = moveRange(fe, around: from), range.contains(to), runtime.moveRow(fe, from: from, to: to) else { return false }
        updateForReorder(animation: 0, curve: nil)
        runtime.performMove(fe, from: from, to: to)
        NSAccessibility.post(element: self, notification: .layoutChanged)
        return true
    }
}
