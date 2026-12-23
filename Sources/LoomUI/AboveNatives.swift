import AppKit
import LoomCore

extension CALayer: LoomRaisedLayer {}

final class LoomRaisedView: NSView {
    let plane: LoomRaisedPlane
    weak var owner: LoomView?
    weak var scroll: Element?
    weak var space: CALayer?
    let content = CALayer()

    init(frame frameRect: NSRect, plane: LoomRaisedPlane = .above) {
        self.plane = plane
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        if plane != .overMedia { layer?.masksToBounds = true }
        if plane == .below {
            autoresizingMask = [.width, .height]
            layer?.zPosition = LoomView.belowPlaneZ
        }
        content.anchorPoint = .zero
        content.actions = ["bounds": NSNull(), "position": NSNull(), "sublayers": NSNull()]
        layer?.addSublayer(content)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {}
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { plane == .below ? nil : super.accessibilityChildren() }
    override func menu(for event: NSEvent) -> NSMenu? { plane == .below ? nil : super.menu(for: event) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard plane != .below, let owner, !isHidden else { return nil }
        if plane == .overMedia {
            guard let scroll else { return nil }
            return owner.renderer.scrollRaisedHit(convert(point, from: superview), scroll: scroll) ? owner : nil
        }
        if let v = super.hitTest(point), v !== self { return v }
        let p = convert(point, from: superview)
        return owner.renderer.raisedHit(p, in: content) ? owner : nil
    }

    func fit(_ bounds: CGRect) {
        if frame != bounds { frame = bounds }
        let inner = CGRect(origin: .zero, size: bounds.size)
        if content.frame != inner {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            content.frame = inner
            CATransaction.commit()
        }
    }
}

extension Renderer {
    static func reaches(_ l: CALayer, _ top: CALayer) -> Bool {
        var x: CALayer? = l
        while let y = x {
            if y === top { return true }
            x = y.superlayer
        }
        return false
    }

    func routeRaised(_ e: Element, host: CALayer, offset: CGPoint, forced: Bool, visible: CGRect?, revisit: Bool, shallow: Bool = false) -> Bool {
        let anchor: LoomRaisedAnchor<CALayer>, target: LoomRaisedTarget<CALayer>
        var entered = false
        switch raisedContent.route(e, in: host, target: { walkingLifted ? nil : raisedTarget(e) }) {
        case .ordinary:
            return false
        case let .leaves(previous):
            leaveRaised(e, previous)
            walk(e, host: host, offset: offset, forced: true, visible: visible, revisit: revisit)
            return true
        case let .stays(current, place):
            anchor = current
            target = place
        case let .enters(place, previous):
            if let previous { leaveRaised(e, previous) }
            if e.rendered || e.renderObject != nil { detach(e) }
            anchor = LoomRaisedAnchor(e, layer: Renderer.raisedLayer(), target: place)
            target = place
            entered = true
            raisedContent.add(anchor, for: e)
        }
        if anchor.layer.superlayer !== target.host { target.host.addSublayer(anchor.layer) }
        anchor.follow(target, source: host, offset: offset, fade: Renderer.ownFade(e)?.duration ?? 0)
        if target.plane != .overMedia { placeRaised(anchor) }
        else if entered { placeScrollRaised(anchor, animation: 0) }
        walk(e, host: anchor.layer, offset: .zero, forced: forced || entered, visible: nil, revisit: revisit, shallow: shallow && !entered)
        return true
    }

    private func leaveRaised(_ e: Element, _ anchor: LoomRaisedAnchor<CALayer>) {
        detach(e)
        anchor.layer.removeFromSuperlayer()
        raisedContent.remove(ObjectIdentifier(e))
    }

    private static func raisedLayer() -> CALayer {
        let layer = CALayer()
        layer.anchorPoint = .zero
        layer.masksToBounds = true
        layer.actions = ["bounds": NSNull(), "position": NSNull(), "sublayers": NSNull(), "cornerRadius": NSNull(), "opacity": NSNull()]
        return layer
    }

    private func raisedTarget(_ e: Element) -> LoomRaisedTarget<CALayer>? {
        raisedContent.target(of: e, marks: overMedia, hosts: LoomRaisedHosts(
            above: raisedHost, below: loweredHost, inScroll: raisedScrollHost, overMedia: scrollRaisedHost,
            raisesInLists: raisedScrollHost != nil && liftsOverMedia && followsMedia, content: Renderer.contentScrollingDown
        ))
    }

    private static func contentScrollingDown(_ e: Element) -> CALayer? {
        (e.renderObject as? ScrollLayer).flatMap { $0.horizontal ? nil : $0.content }
    }

    static func raisingScroll(_ e: Element) -> Element? {
        LoomRaisedSpace.overMedia(e) { contentScrollingDown($0) != nil }
    }

    func markOverMedia(_ media: Element) {
        overMedia.markContent(over: media) { Renderer.raisingScroll(media) != nil }
    }

    static func raisedScrollBounds(_ content: CALayer) -> CGRect {
        guard let viewport = content.superlayer else { return content.bounds }
        return LoomMediaScrollGeometry.raisedBounds(documentBounds: content.bounds, containerBounds: viewport.bounds)
    }

    private static func frame(of element: Element, in space: CALayer) -> CGRect? {
        guard let layer = element.renderObject as? CALayer, reaches(layer, space) else { return nil }
        return layer.convert(layer.bounds, to: space)
    }

    @discardableResult
    func placeScrollRaised(_ a: LoomRaisedAnchor<CALayer>, animation: Double) -> Bool {
        guard let e = a.element, let scroll = a.scroll, let space = (scroll.renderObject as? ScrollLayer)?.content,
              let source = a.source, Renderer.reaches(source, space), a.layer.superlayer != nil else { return false }
        let placement = LoomRaisedPlacement(of: e, at: space.convert(a.offset, from: source), area: Renderer.raisedScrollBounds(space),
                                            limit: nil, inScroll: true, until: scroll) { Renderer.frame(of: $0, in: space) }
        a.origin = placement.origin
        a.clip = placement.visible
        let bounds = placement.bounds, position = placement.clip.origin
        let l = a.layer
        if l.bounds != bounds { l.bounds = bounds }
        if l.cornerRadius != placement.cornerRadius { l.cornerRadius = placement.cornerRadius }
        if l.position != position {
            let from = l.presentation()?.position ?? l.position
            l.position = position
            if animation > 0 {
                let move = CABasicAnimation(keyPath: "position")
                move.fromValue = NSValue(point: from)
                move.toValue = NSValue(point: position)
                move.duration = animation
                move.timingFunction = CAMediaTimingFunction(name: .easeOut)
                l.add(move, forKey: "position")
            }
        }
        return true
    }

    func syncScrollRaised(animation: Double) {
        guard !scrollRaised.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (id, a) in raisedContent.lost(.overMedia, place: { placeScrollRaised($0, animation: animation) }) {
            raisedContent.remove(id)
            Renderer.dropRaised(a.layer, animation: animation, fade: a.fade)
        }
        CATransaction.commit()
    }

    func scrollRaisedHit(_ p: CGPoint, scroll: Element) -> Bool {
        raisedContent.isHit(p, over: scroll, paints: LoomView.paintedHit)
    }

    func scrollRaisedFrame(_ l: CALayer, frame: CGRect) -> CGRect? {
        raisedContent.frameOverMedia(frame, of: l, in: root) { ($0.renderObject as? ScrollLayer)?.content }
    }

    @discardableResult
    func placeRaised(_ a: LoomRaisedAnchor<CALayer>) -> Bool {
        var open = true
        return placeRaised(a, transaction: &open)
    }

    func placeRaised(_ a: LoomRaisedAnchor<CALayer>, transaction open: inout Bool) -> Bool {
        guard let e = a.element, let source = a.source else { return false }
        let space: CALayer
        if a.inScroll {
            guard let s = a.space else { return false }
            space = s
        } else {
            space = root
        }
        guard Renderer.reaches(source, space) else { return false }
        let area = a.inScroll ? Renderer.raisedScrollBounds(space) : space.bounds
        let placement = LoomRaisedPlacement(of: e, at: space.convert(a.offset, from: source), area: area,
                                            limit: space.bounds, inScroll: a.inScroll) { Renderer.frame(of: $0, in: space) }
        a.origin = placement.origin
        a.clip = placement.visible
        let bounds = placement.bounds, position = placement.clip.origin, radius = placement.cornerRadius, maskFrame = placement.maskFrame
        let l = a.layer
        let masks = placement.clipped || a.inScroll || raisedClipsToRoot
        if l.masksToBounds != masks {
            openPlacement(&open)
            l.masksToBounds = masks
        }
        guard l.bounds != bounds || l.position != position || l.cornerRadius != radius || l.mask?.frame != maskFrame else { return true }
        openPlacement(&open)
        if l.bounds != bounds { l.bounds = bounds }
        if l.position != position { l.position = position }
        if l.cornerRadius != radius { l.cornerRadius = radius }
        if let maskFrame {
            let mask = l.mask ?? CALayer()
            if l.mask == nil {
                mask.backgroundColor = CGColor(gray: 0, alpha: 1)
                l.mask = mask
            }
            mask.frame = maskFrame
        } else if l.mask != nil {
            l.mask = nil
        }
        return true
    }

    func openPlacement(_ open: inout Bool) {
        guard !open else { return }
        open = true
        placements += 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
    }

    func syncRaised(animation: Double, below: Bool = false) {
        var open = false
        for (id, a) in raisedContent.lost(below ? .below : .above, place: { placeRaised($0, transaction: &open) }) {
            openPlacement(&open)
            raisedContent.remove(id)
            Renderer.dropRaised(a.layer, animation: animation, fade: a.fade)
        }
        if open { CATransaction.commit() }
    }

    static func dropRaised(_ l: CALayer, animation: Double, fade: Double) {
        let sublayers = l.sublayers ?? []
        let retiring = sublayers.compactMap { $0.animation(forKey: "retire")?.duration }
        switch LoomRaisedRetirement(animation: animation, fade: fade, retiring: retiring, empty: sublayers.isEmpty) {
        case let .remove(delay):
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { l.removeFromSuperlayer() }
        case .removeNow:
            l.removeFromSuperlayer()
        case let .fadeOut(duration):
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = l.presentation()?.opacity ?? l.opacity
            fade.toValue = 0
            fade.duration = duration
            CATransaction.begin()
            CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
            l.opacity = 0
            l.add(fade, forKey: "retire")
            CATransaction.commit()
        }
    }

    func raisedFrame(_ l: CALayer, frame: CGRect) -> CGRect? {
        raisedContent.frame(frame, of: l, in: root)
    }

    func raisedHit(_ p: CGPoint, in top: CALayer) -> Bool {
        raisedContent.isHit(p, in: top, paints: LoomView.paintedHit)
    }
}

extension LoomView {
    static let belowPlaneZ: CGFloat = -1000

    func raisedLayerHost(forLift: Bool = false, below: Bool = false) -> LoomRaisedView {
        if !forLift, let view = below ? belowView : raisedView { return view }
        let v = LoomRaisedView(frame: bounds, plane: below ? .below : .above)
        if forLift { return v }
        v.owner = self
        v.fit(bounds)
        if below {
            belowView = v
            addSubview(v, positioned: .below, relativeTo: nil)
        } else {
            raisedView = v
            addSubview(v)
        }
        return v
    }

    func syncRaisedView(animation: Double, below: Bool = false) {
        renderer.syncRaised(animation: animation, below: below)
        if !below, !scrollRaisedViews.isEmpty { pruneScrollRaisedViews(retry: true) }
        guard let view = below ? belowView : raisedView else { return }
        if prunePlane(below: below, delay: animation) { return }
        view.fit(bounds)
        if !below { raiseAboveNatives() }
    }

    @discardableResult
    private func prunePlane(below: Bool, delay: Double, tries: Int = LoomRaisedPrune.tries) -> Bool {
        guard let view = below ? belowView : raisedView else { return false }
        let used = below ? !renderer.lowered.isEmpty : !renderer.raised.isEmpty
        switch LoomRaisedPrune(used: used, empty: view.subviews.isEmpty && view.content.sublayers?.isEmpty != false, delay: delay, tries: tries) {
        case .keep:
            return false
        case .remove:
            view.removeFromSuperview()
            if below { belowView = nil } else { raisedView = nil }
            return true
        case let .retry(wait, tries):
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.prunePlane(below: below, delay: LoomRaisedPrune.retryDelay, tries: tries)
            }
            return false
        }
    }

    func raiseAboveNatives() {
        guard let v = raisedView, v.superview === self else { return }
        let lift = reorder?.lift?.host ?? dropShield.flatMap { $0.superview === self ? $0 : nil }
        restack(v, below: lift)
    }

    private func restack(_ view: NSView, below ceiling: NSView?) {
        let views = subviews
        guard let index = views.firstIndex(of: view) else { return }
        let limit = ceiling.flatMap { views.firstIndex(of: $0) }
        guard ceiling == nil || limit != nil, let move = LoomScrollPlane.move(from: index, below: limit, count: views.count) else { return }
        switch move {
        case let .below(neighbour): addSubview(view, positioned: .below, relativeTo: views[neighbour])
        case .top: addSubview(view, positioned: .above, relativeTo: nil)
        }
    }

    func raisedParent(for e: Element) -> NSView? {
        guard !renderer.raised.isEmpty, raisedView != nil || !scrollRaisedViews.isEmpty else { return nil }
        guard let a = renderer.raisedContent.anchor(above: e) else { return nil }
        let top = a.layer.superlayer
        if let v = raisedView, scrollRaisedViews.isEmpty || top === v.content { return v }
        return scrollRaisedViews.values.first { top === $0.content }
    }

    func raisedScrollLayerHost(for x: Element) -> CALayer? {
        guard mediaFollowsScroll || hostedViewsFollowScroll, x.kind == .scroll, let s = x.renderObject as? ScrollLayer, !s.horizontal else { return nil }
        let id = ObjectIdentifier(x)
        if let v = scrollRaisedViews[id], v.superview != nil, v.space === s.content { return v.content }
        let container = mediaContainer(scroll: x, layer: s)
        placeScrollContainer(container, scroll: x, layer: s)
        scrollRaisedViews[id]?.removeFromSuperview()
        let v = LoomRaisedView(frame: container.raisedBounds)
        v.owner = self
        v.scroll = x
        v.space = s.content
        v.fit(container.raisedBounds)
        container.document.addSubview(v)
        scrollRaisedViews[id] = v
        return v.content
    }

    private func placeScrollContainer(_ c: LoomMediaScrollContainer, scroll x: Element, layer s: ScrollLayer) {
        if s.mirrorDocument !== c.document { s.mirrorDocument = c.document }
        c.place(frame: renderer.layerFrame(x, in: renderer.root) ?? .zero, content: s.content)
    }

    func placeScrollRaisedViews(_ placed: inout Set<ObjectIdentifier>) {
        for (id, v) in scrollRaisedViews {
            guard let c = mediaContainers[id], v.superview === c.document else { continue }
            if !placed.contains(id), let x = v.scroll, let s = x.renderObject as? ScrollLayer, s.superlayer != nil, s.content === v.space {
                placed.insert(id)
                placeScrollContainer(c, scroll: x, layer: s)
            }
            v.fit(c.raisedBounds)
            if c.document.subviews.last !== v { c.document.addSubview(v, positioned: .above, relativeTo: nil) }
            if c.superview === self { keepAboveNatives(c) }
        }
    }

    private func keepAboveNatives(_ c: NSView) {
        restack(c, below: raisedView.flatMap { $0.superview === self ? $0 : nil } ?? reorder?.lift?.host)
    }

    func pruneScrollRaisedViews(retry: Bool) {
        var waiting = false
        for (id, v) in scrollRaisedViews {
            let empty = v.subviews.isEmpty && v.content.sublayers?.isEmpty != false
            switch LoomRaisedPrune(used: renderer.raisedContent.fills(v.content), empty: empty, delay: 0, tries: retry ? 1 : 0) {
            case .keep: break
            case .retry: waiting = true
            case .remove:
                v.removeFromSuperview()
                scrollRaisedViews[id] = nil
            }
        }
        guard waiting else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.pruneScrollRaisedViews(retry: false)
        }
    }
}
