import LoomCore
import LoomGeometry

enum LoomRaisedPlane {
    case below
    case overMedia
    case above
}

protocol LoomRaisedLayer: AnyObject {
    associatedtype Parent
    var superlayer: Parent? { get }
    func convert(_ rect: CGRect, to layer: Parent?) -> CGRect
}

final class LoomRaisedAnchor<Layer: LoomRaisedLayer> where Layer.Parent == Layer {
    weak var element: Element?
    let plane: LoomRaisedPlane
    let layer: Layer
    private(set) weak var scroll: Element?
    private(set) weak var source: Layer?
    private(set) weak var space: Layer?
    private(set) var inScroll = false
    private(set) var offset = CGPoint.zero
    private(set) var fade = 0.0
    var origin = CGPoint.zero
    var clip = CGRect.zero

    init(_ element: Element, layer: Layer, target: LoomRaisedTarget<Layer>) {
        self.element = element
        self.layer = layer
        plane = target.plane
        scroll = target.scroll
    }

    func follow(_ target: LoomRaisedTarget<Layer>, source: Layer, offset: CGPoint, fade: Double) {
        inScroll = target.space != nil
        space = target.space
        self.source = source
        self.offset = offset
        self.fade = fade
    }
}

struct LoomRaisedTarget<Layer: LoomRaisedLayer> where Layer.Parent == Layer {
    let plane: LoomRaisedPlane
    let host: Layer
    var anchor: LoomRaisedAnchor<Layer>?
    var space: Layer?
    var scroll: Element?
}

struct LoomRaisedHosts<Layer: LoomRaisedLayer> where Layer.Parent == Layer {
    var above: (() -> Layer?)?
    var below: (() -> Layer?)?
    var inScroll: ((Element) -> Layer?)?
    var overMedia: ((Element) -> Layer?)?
    var raisesInLists = false
    let content: (Element) -> Layer?
}

enum LoomRaisedRoute<Layer: LoomRaisedLayer> where Layer.Parent == Layer {
    case ordinary
    case leaves(LoomRaisedAnchor<Layer>)
    case stays(LoomRaisedAnchor<Layer>, LoomRaisedTarget<Layer>)
    case enters(LoomRaisedTarget<Layer>, from: LoomRaisedAnchor<Layer>?)
}

struct LoomRaisedContent<Layer: LoomRaisedLayer> where Layer.Parent == Layer {
    private(set) var above: [ObjectIdentifier: LoomRaisedAnchor<Layer>] = [:]
    private(set) var below: [ObjectIdentifier: LoomRaisedAnchor<Layer>] = [:]
    private(set) var overMedia: [ObjectIdentifier: LoomRaisedAnchor<Layer>] = [:]

    mutating func add(_ anchor: LoomRaisedAnchor<Layer>, for element: Element) {
        let id = ObjectIdentifier(element)
        remove(id)
        switch anchor.plane {
        case .above: above[id] = anchor
        case .below: below[id] = anchor
        case .overMedia: overMedia[id] = anchor
        }
    }

    mutating func remove(_ id: ObjectIdentifier) {
        above[id] = nil
        below[id] = nil
        overMedia[id] = nil
    }

    func route(_ element: Element, in host: Layer, target: () -> LoomRaisedTarget<Layer>?) -> LoomRaisedRoute<Layer> {
        let id = ObjectIdentifier(element)
        let previous = above[id] ?? below[id] ?? overMedia[id]
        if let previous, previous.layer === host { return .ordinary }
        guard let target = target() else { return previous.map { .leaves($0) } ?? .ordinary }
        if let anchor = target.anchor { return .stays(anchor, target) }
        return .enters(target, from: previous)
    }

    func target(of element: Element, marks: LoomOverMediaMarks, hosts: LoomRaisedHosts<Layer>) -> LoomRaisedTarget<Layer>? {
        let id = ObjectIdentifier(element)
        if element.style.aboveNatives { return targetAbove(element, above[id], hosts) }
        if element.style.belowNatives, Self.sinks(element), let host = below[id]?.layer.superlayer ?? hosts.below?() {
            return LoomRaisedTarget(plane: .below, host: host, anchor: below[id])
        }
        guard let mark = marks[id], mark.element === element else { return nil }
        mark.suspended = !LoomOverMediaMarks.staysOverMedia(element)
        guard !mark.suspended, let scroll = LoomRaisedSpace.overMedia(element, scrollsDown: { hosts.content($0) != nil }) else { return nil }
        let anchor = overMedia[id].flatMap { $0.scroll === scroll ? $0 : nil }
        guard let host = anchor?.layer.superlayer ?? hosts.overMedia?(scroll) else { return nil }
        return LoomRaisedTarget(plane: .overMedia, host: host, anchor: anchor, scroll: scroll)
    }

    private func targetAbove(_ element: Element, _ anchor: LoomRaisedAnchor<Layer>?, _ hosts: LoomRaisedHosts<Layer>) -> LoomRaisedTarget<Layer>? {
        guard let space = LoomRaisedSpace(of: element, raisesInLists: hosts.raisesInLists) else { return nil }
        guard case let .scroll(scroll) = space else {
            guard anchor?.inScroll != true, let host = anchor?.layer.superlayer ?? hosts.above?() else { return nil }
            return LoomRaisedTarget(plane: .above, host: host, anchor: anchor)
        }
        guard let inScroll = hosts.inScroll, let content = hosts.content(scroll) else { return nil }
        if let anchor, anchor.inScroll, anchor.space === content, let host = anchor.layer.superlayer {
            return LoomRaisedTarget(plane: .above, host: host, anchor: anchor, space: content)
        }
        guard let host = inScroll(scroll) else { return nil }
        return LoomRaisedTarget(plane: .above, host: host, anchor: anchor, space: content)
    }

    private static func sinks(_ element: Element) -> Bool {
        var ancestor = element.parent
        while let parent = ancestor {
            if LoomOverMediaMarks.liftStops(parent) || parent.style.aboveNatives || parent.style.belowNatives { return false }
            ancestor = parent.parent
        }
        return true
    }

    func lost(_ plane: LoomRaisedPlane, place: (LoomRaisedAnchor<Layer>) -> Bool) -> [(id: ObjectIdentifier, anchor: LoomRaisedAnchor<Layer>)] {
        let anchors = plane == .above ? above : plane == .below ? below : overMedia
        return anchors.compactMap { id, anchor in
            anchor.element?.rendered == true && place(anchor) ? nil : (id, anchor)
        }
    }

    func isHit(_ point: CGPoint, in top: Layer, paints: (Element, CGPoint) -> Bool) -> Bool {
        above.values.contains { $0.layer.superlayer === top && Self.isHit($0, point, paints) }
    }

    func isHit(_ point: CGPoint, over scroll: Element, paints: (Element, CGPoint) -> Bool) -> Bool {
        overMedia.values.contains { $0.scroll === scroll && Self.isHit($0, point, paints) }
    }

    private static func isHit(_ anchor: LoomRaisedAnchor<Layer>, _ point: CGPoint, _ paints: (Element, CGPoint) -> Bool) -> Bool {
        guard let element = anchor.element, element.rendered, anchor.clip.contains(point) else { return false }
        return paints(element, CGPoint(x: point.x - anchor.origin.x, y: point.y - anchor.origin.y))
    }

    func frame(_ rect: CGRect, of layer: Layer, in root: Layer) -> CGRect? {
        guard let anchor = Self.holder(of: layer, below: root, in: [above, below]) else { return nil }
        let placed = Self.place(rect, of: layer, in: anchor)
        return anchor.inScroll ? anchor.space?.convert(placed, to: root) : placed
    }

    func frameOverMedia(_ rect: CGRect, of layer: Layer, in root: Layer, content: (Element) -> Layer?) -> CGRect? {
        guard let anchor = Self.holder(of: layer, below: root, in: [overMedia]), let space = anchor.scroll.flatMap(content) else { return nil }
        return space.convert(Self.place(rect, of: layer, in: anchor), to: root)
    }

    private static func holder(of layer: Layer, below root: Layer, in planes: [[ObjectIdentifier: LoomRaisedAnchor<Layer>]]) -> LoomRaisedAnchor<Layer>? {
        var current: Layer? = layer
        while let layer = current, layer !== root {
            for anchors in planes {
                if let anchor = anchors.values.first(where: { $0.layer === layer }) { return anchor }
            }
            current = layer.superlayer
        }
        return nil
    }

    private static func place(_ rect: CGRect, of layer: Layer, in anchor: LoomRaisedAnchor<Layer>) -> CGRect {
        layer.convert(rect, to: anchor.layer).offsetBy(dx: anchor.origin.x, dy: anchor.origin.y)
    }

    func anchor(above element: Element) -> LoomRaisedAnchor<Layer>? {
        var current: Element? = element
        while let candidate = current {
            if candidate.style.aboveNatives, let anchor = above[ObjectIdentifier(candidate)] { return anchor }
            current = candidate.parent
        }
        return nil
    }

    func fills(_ top: Layer) -> Bool { above.values.contains { $0.layer.superlayer === top } }

    func covers(_ scroll: Element) -> Bool { overMedia.values.contains { $0.scroll === scroll } }
}
