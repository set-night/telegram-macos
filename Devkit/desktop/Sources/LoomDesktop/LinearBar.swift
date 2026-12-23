import Foundation
import LoomCore

final class LinearBar {
    struct Shown {
        let geometry: LoomLinearGeometry
        let progress: CGRect
        let scrubber: CGRect?
        let wait: Double?
    }

    private var player = LoomLinearPlayer()
    private var width: CGFloat = -1
    private var stamp: UInt32?
    private var options = LoomLinearOptions(.null)
    private var playback: LoomLinearOptions.Playback?
    private(set) var shown: Shown?

    static func holds(_ e: Element) -> Bool { e.kind == .slider && e.style.lineWidth != nil && e.style.linear != .null }

    static func options(_ e: Element) -> LoomLinearOptions { LoomLinearOptions(e.style.linear) }

    static func container(_ e: Element, _ options: LoomLinearOptions) -> CGRect {
        options.container(in: CGRect(origin: .zero, size: e.frame.size), height: max(0, e.style.lineWidth ?? 0), insets: e.style.padding, scale: 1)
    }

    func show(_ e: Element, scrubbed: CGFloat?, scrubber size: (String) -> CGSize?, scale: CGFloat, visible: Bool, at time: Double) -> (LoomLinearOptions, Shown) {
        let s = e.style
        if stamp != e.styleStamp {
            stamp = e.styleStamp
            options = Self.options(e)
            playback = LoomLinearOptions.playback(s.playback)
        }
        let bounds = CGRect(origin: .zero, size: e.frame.size)
        let value = scrubbed ?? LoomLinearGeometry.value(s.value, from: s.minValue, to: s.maxValue)
        let geometry = LoomLinearGeometry(options, value: value, height: max(0, s.lineWidth ?? 0), insets: s.padding, bounds: bounds, scale: scale)
        let knob = options.scrubber.isEmpty ? nil : size(options.scrubber)
        let made: Shown
        if let playback, scrubbed == nil {
            if width != geometry.container.width { player = LoomLinearPlayer() }
            width = geometry.container.width
            if player.source != playback { _ = player.apply(playback, at: time, attached: player.isRunning(at: time), width: width) }
            let position = player.position(at: time)
            made = Shown(geometry: geometry, progress: geometry.progress(playedTo: position), scrubber: knob.map { geometry.scrubber($0, in: bounds, playedTo: position) },
                         wait: !visible ? nil : player.wait(at: time, steps: Double(width * scale)).map { max(1.0 / 60, $0) })
        } else {
            player = LoomLinearPlayer()
            made = Shown(geometry: geometry, progress: geometry.progress, scrubber: knob.map { geometry.scrubber($0, in: bounds) }, wait: nil)
        }
        shown = made
        return (options, made)
    }
}

final class LinearScrubber {
    private weak var held: Element?
    private var action: Int32?
    private var fraction: CGFloat?
    private weak var hovered: Element?
    private var value: Double?

    func fraction(of e: Element) -> CGFloat? { held === e ? fraction : nil }

    func report(_ e: Element, _ phase: String, _ value: Double? = nil, _ runtime: LoomRuntime) {
        guard let action = e.style.onScrub else { return }
        runtime.perform(action: action, on: e, arguments: [.string(phase), value.map { .double($0) } ?? .null], directInput: phase != "hover")
    }

    private static func value(_ e: Element, _ fraction: Double) -> Double { e.style.minValue + fraction * (e.style.maxValue - e.style.minValue) }

    private static func scrubbed(_ e: Element, _ local: CGPoint) -> Double {
        let options = LinearBar.options(e)
        return value(e, options.scrubFraction(atX: local.x, bounds: CGRect(origin: .zero, size: e.frame.size), container: LinearBar.container(e, options)))
    }

    static func tracks(_ e: Element) -> Bool { LinearBar.holds(e) && e.style.onScrub != nil && !e.style.disabled }

    func hover(_ target: (element: Element, local: CGPoint)?, _ runtime: LoomRuntime) {
        if let old = hovered, old !== target?.element {
            hovered = nil
            value = nil
            if !old.style.disabled { report(old, "hover", nil, runtime) }
        }
        guard let (e, local) = target else { return }
        let next = Self.scrubbed(e, local)
        guard hovered !== e || value != next else { return }
        hovered = e
        value = next
        report(e, "hover", next, runtime)
    }

    func press(_ e: Element, _ local: CGPoint, _ runtime: LoomRuntime) {
        guard !e.style.disabled else { return }
        held = e
        action = e.style.onScrub
        fraction = nil
        report(e, "start", nil, runtime)
        let options = LinearBar.options(e)
        guard !options.live else { return }
        fraction = LoomLinearGeometry.fraction(atX: local.x, in: LinearBar.container(e, options))
        report(e, "move", nil, runtime)
    }

    func drag(_ e: Element, _ local: CGPoint, _ runtime: LoomRuntime) -> Double? {
        guard held === e else { return nil }
        let options = LinearBar.options(e)
        if e.style.onScrub != nil {
            let next = Self.scrubbed(e, local)
            if hovered === e, value != next {
                value = next
                report(e, "hover", next, runtime)
            }
            if !options.live { report(e, "move", next, runtime) }
        }
        let f = LoomLinearGeometry.fraction(atX: local.x, in: LinearBar.container(e, options))
        guard options.live else {
            fraction = f
            return nil
        }
        return Self.value(e, Double(Float(f)))
    }

    func release(_ e: Element, _ local: CGPoint, cancelled: Bool, _ runtime: LoomRuntime) -> Double? {
        guard held === e else { return nil }
        let started = action
        drop()
        guard !cancelled else {
            if hovered === e, e.style.disabled {
                hovered = nil
                value = nil
            }
            if started != nil, e.style.onScrub == started { report(e, "end", nil, runtime) }
            return nil
        }
        report(e, "end", nil, runtime)
        return Self.value(e, Double(Float(LoomLinearGeometry.fraction(atX: local.x, in: LinearBar.container(e, LinearBar.options(e))))))
    }

    func drop() {
        held = nil
        action = nil
        fraction = nil
    }
}

extension Painter {
    func linear(_ e: Element, _ look: Look, _ c: Canvas, _ visible: Area) {
        let bar = look.bar ?? LinearBar()
        look.bar = bar
        let (options, shown) = bar.show(e, scrubbed: scrubber.fraction(of: e), scrubber: images.size, scale: CGFloat(scale),
                                       visible: c.t.area(CGRect(origin: .zero, size: e.frame.size)).touches(visible), at: media)
        let g = shown.geometry, s = e.style, loaded = palette.ink(ColorRef(options.fetchingColor), "disabledTrack")
        c.clipping(g.container, Radii(Double(g.radius)).clamped(g.container.size)) { clipped in
            clipped.fill(g.container, Radii(Double(g.radius)).clamped(g.container.size), palette.ink(s.background))
            func fill(_ rect: CGRect, _ radius: CGFloat, _ ink: Ink?) {
                clipped.fill(rect.offsetBy(dx: g.container.minX, dy: g.container.minY), Radii(Double(radius)).clamped(rect.size), ink)
            }
            fill(g.fetching, g.trackRadius, loaded)
            for range in g.ranges { fill(range, g.trackRadius, loaded) }
            if let preview = g.preview { fill(preview, 0, palette.ink(ColorRef(options.previewColor))) }
            fill(shown.progress, g.progressRadius, palette.ink(s.tint, "accent"))
        }
        if let rect = shown.scrubber { draw(options.scrubber, c, rect, Radii(), mode: "stretch", current: palette.ink(e.effectiveForeground, "text"), tint: nil) }
        if let wait = shown.wait { again(wait) }
    }
}
