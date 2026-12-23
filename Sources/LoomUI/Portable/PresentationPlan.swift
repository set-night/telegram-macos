import Foundation
import LoomCore

enum LoomPresentationPlan {
    enum Move: Equatable {
        case none
        case jump
        case animate(LoomCurve)
    }

    static func routes<Host: AnyObject, Route: AnyObject>(_ hosts: [(element: Element, host: Host)], previous: [ObjectIdentifier: Route],
                                                          shown: (Route) -> (element: Element?, host: Host?), make: (Element, Host) -> Route) -> (routes: [ObjectIdentifier: Route], changed: [Route]) {
        var next: [ObjectIdentifier: Route] = [:]
        for (element, host) in hosts {
            let id = ObjectIdentifier(element)
            if let current = previous[id], case let known = shown(current), known.element === element, known.host === host {
                next[id] = current
            } else {
                next[id] = make(element, host)
            }
        }
        func differs(_ route: Route, from other: [ObjectIdentifier: Route]) -> Bool {
            guard let element = shown(route).element else { return false }
            return other[ObjectIdentifier(element)] !== route
        }
        return (next, previous.values.filter { differs($0, from: next) } + next.values.filter { differs($0, from: previous) })
    }

    static func markForRender(_ element: Element) {
        element.forEachDescendant { $0.touched = true }
        var current: Element? = element
        while let element = current {
            element.touched = true
            current = element.parent
        }
    }

    static func move(from frame: CGRect, to target: CGRect, animation: Double, curve: LoomCurve?) -> Move {
        guard frame != target else { return .none }
        guard animation > 0 else { return .jump }
        return .animate(curve ?? LoomCurve(kind: .timing("easeOut"), duration: animation, delay: 0))
    }

    static func foregroundHit(_ e: Element, _ p: CGPoint, painted: (Element, CGPoint) -> Bool) -> Bool {
        let s = e.style
        if s.hidden || s.hitThrough { return false }
        if s.aboveNatives { return painted(e, p) }
        if e.kind.isTransparent { return e.children.contains { foregroundHit($0, p, painted: painted) } }
        let f = e.frame
        if s.clip && !f.contains(p) { return false }
        let inner = CGPoint(x: p.x - f.minX - (e.kind.isScroll ? -e.scrollOffset.x : 0), y: p.y - f.minY - (e.kind.isScroll ? -e.scrollOffset.y : 0))
        return e.children.contains { foregroundHit($0, inner, painted: painted) }
    }
}
