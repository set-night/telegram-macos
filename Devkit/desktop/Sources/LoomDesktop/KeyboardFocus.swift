import CLoomHost
import Foundation
import LoomCore

enum KeyboardFocus {
    struct Ring {
        let frame: CGRect
        let radius: Double
    }

    static func stops(at e: Element) -> Bool {
        let s = e.style
        guard !s.disabled else { return false }
        if Field.takes(e) { return true }
        switch e.kind {
        case .colorPicker: return false
        case .button, .toggle, .slider, .stepSlider, .segments, .chart, .chartPreview, .chartLegend: return Screen.interactive(e)
        default: return s.onTap != nil || s.onLongPress != nil
        }
    }

    static func takes(_ name: String, _ e: Element) -> Bool {
        switch name {
        case "space", "enter", "escape": return true
        case "left", "right": return e.kind == .slider || e.kind == .stepSlider
        case "up", "down": return e.kind == .slider && e.style.vertical
        default: return false
        }
    }

    static func presses(_ e: Element) -> Bool {
        ![.slider, .stepSlider, .segments, .chart, .chartPreview, .chartLegend].contains(e.kind) && !(e.kind == .button && e.style.disabled)
    }

    static func change(_ name: String, _ e: Element) -> Double {
        let s = e.style, forward = name == "up" || name == "right" && !s.flipsForRightToLeft || name == "left" && s.flipsForRightToLeft
        let step = e.kind == .stepSlider ? 1 : s.step.flatMap { $0 > 0 ? $0 : nil } ?? (s.maxValue - s.minValue) / 20
        return forward ? step : -step
    }

    static func page(of pager: Element) -> Element? {
        let pages = pager.layoutChildren
        return pages.indices.contains(pager.selectedPage) ? pages[pager.selectedPage] : nil
    }
}

extension Screen {
    func tabStops(keeping current: Element?) -> [Element] {
        var stops: [Element] = []
        func visit(_ e: Element) {
            if e.style.hidden || e.style.skipsTab { return }
            if e === current || KeyboardFocus.stops(at: e) {
                stops.append(e)
                if !e.style.disabled, e.kind == .button || e.style.onTap != nil { return }
            }
            if e.isPager { return KeyboardFocus.page(of: e).map(visit) ?? () }
            for child in e.children where e.hostsChosenAlternative(child) { visit(child) }
        }
        visit(root)
        return stops
    }

    func isReachable(_ e: Element) -> Bool {
        var child = e
        while let parent = child.layoutParent {
            if parent.isPager, KeyboardFocus.page(of: parent) !== child { return false }
            child = parent
        }
        return fieldIsVisible(e)
    }

    var focusRing: KeyboardFocus.Ring? {
        guard let e = focused else { return nil }
        let frame = window(e).bounds(CGRect(origin: .zero, size: e.frame.size))
        var ring = frame.insetBy(dx: -3, dy: -3), parent = e.parent
        let radius = max(4, min(Double(e.style.cornerRadius) + 3, Double(ring.height) / 2))
        while let x = parent {
            if x.kind.isScroll {
                let port = window(x).bounds(CGRect(origin: .zero, size: x.frame.size))
                guard port.intersects(frame) else { return nil }
                ring = ring.intersection(port.insetBy(dx: -3, dy: -3))
            }
            parent = x.parent
        }
        return KeyboardFocus.Ring(frame: ring, radius: radius)
    }

    func operate(_ name: String) -> Bool {
        guard let e = focused else { return nestedScreens.contains { $0.operate(name) } }
        guard KeyboardFocus.takes(name, e) else { return false }
        hideTooltips()
        loom_host_redraw()
        if name == "escape" {
            unfocus()
        } else if isBusy(e) {
            return true
        } else if name == "space" || name == "enter" {
            guard KeyboardFocus.presses(e) else { return true }
            let center = CGPoint(x: e.frame.width / 2, y: e.frame.height / 2)
            pressedAt = window(e).apply(center)
            activate(e, center, pressedAt, 0)
        } else if !e.style.disabled {
            step(e, to: currentValue(e.style) + KeyboardFocus.change(name, e))
        }
        return true
    }
}
