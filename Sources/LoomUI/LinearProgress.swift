import AppKit
import LoomCore

final class LoomLinearLayer: CALayer {
    var appliedFrame = CGRect(x: 0, y: 0, width: -1, height: -1)
    var appliedRadius: CGFloat = 0

    override func setNeedsLayout() {}
}

final class LoomLinearBar {
    static let widthKey = "trackWidth" as NSString as String
    static let positionKey = "position" as NSString as String

    let container = LoomLinearBar.plain()
    private let fetchingLayer = LoomLinearBar.track()
    private let previewLayer = LoomLinearBar.track()
    private let progressLayer = LoomLinearBar.track()
    private var rangeLayers: [LoomLinearLayer] = []
    private let scrubber = LoomLinearBar.plain()
    private var hasScrubber = false
    private var options = LoomLinearOptions(.null)
    private var optionsSource: Value = .null
    private var playback: LoomLinearOptions.Playback?
    private var progress: CGFloat = 0
    private var height: CGFloat = 4
    private var insets = Insets()
    private var containerWidth: CGFloat = -1
    var scrubbing: CGFloat?
    var now: () -> CFTimeInterval = { CACurrentMediaTime() }

    private var player = LoomLinearPlayer()

    static func plain() -> LoomLinearLayer {
        let l = LoomLinearLayer()
        l.anchorPoint = .zero
        l.delegate = LoomActionlessDelegate.shared
        l.appliedFrame = CGRect(origin: l.position, size: l.bounds.size)
        return l
    }

    static func track() -> LoomLinearLayer {
        let l = plain()
        l.edgeAntialiasingMask = []
        l.masksToBounds = true
        l.isOpaque = true
        l.loomContinuousCorners = true
        return l
    }

    init() {
        container.masksToBounds = true
        container.loomContinuousCorners = true
        container.addSublayer(fetchingLayer)
        previewLayer.isHidden = true
        container.addSublayer(previewLayer)
        container.addSublayer(progressLayer)
    }

    var current: CGFloat { scrubbing ?? progress }

    func attach(to host: CALayer) {
        guard container.superlayer !== host else { return }
        host.addSublayer(container)
        host.addSublayer(scrubber)
    }

    func detach() {
        container.removeFromSuperlayer()
        scrubber.removeFromSuperlayer()
        reset()
    }

    func reset() {
        for l in [progressLayer, fetchingLayer, scrubber] + rangeLayers { l.removeAllAnimations() }
        player = LoomLinearPlayer()
        scrubbing = nil
        containerWidth = -1
        optionsSource = .null
        playback = nil
        laidOut = false
        painted = Paint()
        paintedValid = false
        widthAnimated = false
        positionAnimated = false
        scrubberName = ""
    }

    func containerFrame(in bounds: CGRect, scale: CGFloat) -> CGRect {
        options.container(in: bounds, height: height, insets: insets, scale: scale)
    }

    func fraction(atX x: CGFloat, bounds: CGRect, scale: CGFloat) -> CGFloat {
        LoomLinearGeometry.fraction(atX: x, in: containerFrame(in: bounds, scale: scale))
    }

    func scrubFraction(atX x: CGFloat, bounds: CGRect, scale: CGFloat) -> Double {
        options.scrubFraction(atX: x, bounds: bounds, container: containerFrame(in: bounds, scale: scale))
    }

    private struct Paint: Equatable {
        var progress: CGColor?
        var container: CGColor?
        var fetching: CGColor?
        var preview: CGColor?
    }
    private var painted = Paint()
    private var paintedValid = false
    private var paintedTint: ColorRef?
    private var paintedBackground: ColorRef?
    private var paintedFetching: Value = .null
    private var paintedPreview: Value = .null
    private var widthAnimated = false
    private var positionAnimated = false
    private var scrubberName = ""
    private var laidOut = false
    private var laidBounds = CGRect.zero
    private var laidScale: CGFloat = 0
    private var laidValue: CGFloat = 0
    private var laidHeight: CGFloat = 0
    private var laidInsets = Insets()
    private var laidPlayback = false
    private var laidContainer = CGRect.zero
    private var playbackPending = false

    private static func set(_ l: LoomLinearLayer, _ frame: CGRect) {
        let old = l.appliedFrame
        if old == frame { return }
        l.appliedFrame = frame
        if old.origin != frame.origin { l.position = frame.origin }
        if old.size != frame.size { l.bounds = CGRect(origin: .zero, size: frame.size) }
    }

    private static func set(_ l: LoomLinearLayer, radius: CGFloat) {
        if l.appliedRadius != radius {
            l.appliedRadius = radius
            l.cornerRadius = radius
        }
    }

    func acceptsMotion(linear: Value) -> Bool { paintedValid && linear == optionsSource }

    func motion(playback v: Value, fraction: CGFloat, lineWidth: CGFloat, bounds: CGRect, scale: CGFloat, curve: LoomCurve?) {
        updatePlayback(v)
        height = lineWidth
        let previous = progress
        progress = fraction.isNaN ? 1 : fraction
        layout(bounds: bounds, scale: scale, animateFrom: curve != nil && playback == nil && scrubbing == nil ? previous : nil, curve: curve)
    }

    private func updatePlayback(_ v: Value) {
        let next = LoomLinearOptions.playback(v)
        guard next != playback else { return }
        if (next == nil) != (playback == nil) { laidOut = false } else { playbackPending = true }
        playback = next
    }

    func configure(_ s: Style, theme: LoomTheme, fraction: CGFloat, lineWidth: CGFloat, bounds: CGRect, scale: CGFloat, curve: LoomCurve?, images: ((String) -> CGImage?)?) {
        if s.linear != optionsSource {
            options = LoomLinearOptions(s.linear)
            optionsSource = s.linear
            laidOut = false
        }
        updatePlayback(s.playback)
        height = lineWidth
        if insets != s.padding { insets = s.padding }
        let previous = progress
        progress = fraction.isNaN ? 1 : fraction
        if paintedValid, paintedTint == s.tint, paintedBackground == s.background, paintedFetching == options.fetchingColor, paintedPreview == options.previewColor {
        } else {
            paintedValid = true
            paintedTint = s.tint
            paintedBackground = s.background
            paintedFetching = options.fetchingColor
            paintedPreview = options.previewColor
            let paint = Paint(progress: theme.color(s.tint, default: "accent"), container: theme.colorOrNil(s.background), fetching: theme.color(ColorRef(options.fetchingColor), default: "disabledTrack"), preview: theme.colorOrNil(ColorRef(options.previewColor)))
            painted = paint
            progressLayer.backgroundColor = paint.progress
            container.backgroundColor = paint.container
            fetchingLayer.backgroundColor = paint.fetching
            for l in rangeLayers { l.backgroundColor = paint.fetching }
            previewLayer.backgroundColor = paint.preview
        }
        if options.scrubber != scrubberName || (hasScrubber && scrubber.contentsScale != scale) {
            scrubberName = options.scrubber
            laidOut = false
            if !options.scrubber.isEmpty, let image = images?(options.scrubber) {
                hasScrubber = true
                scrubber.isHidden = false
                scrubber.contents = image
                scrubber.contentsScale = scale
                scrubber.bounds = CGRect(x: 0, y: 0, width: CGFloat(image.width) / max(1, scale), height: CGFloat(image.height) / max(1, scale))
                scrubber.appliedFrame.size = scrubber.bounds.size
            } else {
                hasScrubber = false
                scrubber.isHidden = true
                scrubber.contents = nil
            }
        }
        layout(bounds: bounds, scale: scale, animateFrom: curve != nil && playback == nil && scrubbing == nil ? previous : nil, curve: curve)
    }

    func layout(bounds: CGRect, scale: CGFloat, animateFrom: CGFloat? = nil, curve: LoomCurve? = nil) {
        let value = current
        if animateFrom == nil, laidOut, laidBounds == bounds, laidScale == scale, laidHeight == height, laidInsets == insets {
            if laidValue == value, !playbackPending { return }
            if laidPlayback, let playback, scrubbing == nil, options.keepsLayout(from: laidValue, to: value) {
                laidValue = value
                playbackPending = false
                applyPlayback(playback, container: laidContainer)
                return
            }
        }
        playbackPending = false
        laidPlayback = false
        laidOut = true
        laidBounds = bounds
        laidScale = scale
        laidValue = value
        laidHeight = height
        laidInsets = insets
        let geometry = LoomLinearGeometry(options, value: value, height: height, insets: insets, bounds: bounds, scale: scale)
        let c = geometry.container
        if c.width != containerWidth {
            player = LoomLinearPlayer()
            for l in [progressLayer, fetchingLayer] + rangeLayers { l.removeAnimation(forKey: LoomLinearBar.widthKey) }
            scrubber.removeAnimation(forKey: LoomLinearBar.positionKey)
            containerWidth = c.width
        }
        LoomLinearBar.set(container, c)
        LoomLinearBar.set(container, radius: geometry.radius)
        LoomLinearBar.set(fetchingLayer, geometry.fetching)
        LoomLinearBar.set(fetchingLayer, radius: geometry.trackRadius)
        while rangeLayers.count > geometry.ranges.count { rangeLayers.removeLast().removeFromSuperlayer() }
        while rangeLayers.count < geometry.ranges.count {
            let l = LoomLinearBar.track()
            l.backgroundColor = painted.fetching
            container.insertSublayer(l, below: previewLayer)
            rangeLayers.append(l)
        }
        for (l, frame) in zip(rangeLayers, geometry.ranges) {
            LoomLinearBar.set(l, frame)
            LoomLinearBar.set(l, radius: geometry.trackRadius)
        }
        if let preview = geometry.preview { LoomLinearBar.set(previewLayer, preview) }
        if previewLayer.isHidden != (geometry.preview == nil) { previewLayer.isHidden = geometry.preview == nil }
        LoomLinearBar.set(progressLayer, radius: geometry.progressRadius)
        let scrubberFrame = geometry.scrubber(scrubber.bounds.size, in: bounds)
        let width = geometry.progress.width
        if let playback, scrubbing == nil {
            laidPlayback = true
            laidContainer = c
            LoomLinearBar.set(progressLayer, CGRect(x: 0, y: 0, width: c.width, height: height))
            if hasScrubber { LoomLinearBar.set(scrubber, geometry.scrubber(scrubber.bounds.size, in: bounds, playedTo: 1)) }
            applyPlayback(playback, container: c)
            return
        }
        if player.source != nil {
            player = LoomLinearPlayer()
            progressLayer.removeAllAnimations()
            scrubber.removeAllAnimations()
        }
        let animating = widthAnimated && progressLayer.animation(forKey: LoomLinearBar.widthKey) != nil
        if !animating { widthAnimated = false }
        let fromWidth = animating ? (progressLayer.presentation()?.bounds.width ?? progressLayer.bounds.width) : progressLayer.bounds.width
        LoomLinearBar.set(progressLayer, geometry.progress)
        if let curve, animateFrom != nil, abs(fromWidth - width) > CGFloat.ulpOfOne {
            progressLayer.add(curve.animation(keyPath: "bounds.size.width", from: NSNumber(value: Double(fromWidth)), to: NSNumber(value: Double(width))), forKey: LoomLinearBar.widthKey)
            widthAnimated = true
        } else if animateFrom == nil, animating {
            progressLayer.removeAnimation(forKey: LoomLinearBar.widthKey)
        }
        guard hasScrubber else { return }
        let moving = positionAnimated && scrubber.animation(forKey: LoomLinearBar.positionKey) != nil
        if !moving { positionAnimated = false }
        let fromOrigin = moving ? (scrubber.presentation()?.position ?? scrubber.position) : scrubber.position
        LoomLinearBar.set(scrubber, scrubberFrame)
        if let curve, animateFrom != nil, fromOrigin != scrubber.position {
            let a = CABasicAnimation(keyPath: "position")
            a.fromValue = NSValue(point: fromOrigin)
            a.toValue = NSValue(point: scrubber.position)
            a.duration = 0.2
            a.timingFunction = curve.timingFunctionOrLinear
            scrubber.add(a, forKey: LoomLinearBar.positionKey)
            positionAnimated = true
        } else if animateFrom == nil, moving {
            scrubber.removeAnimation(forKey: LoomLinearBar.positionKey)
        }
    }

    private func runAttached(at t: Double) -> Bool {
        guard player.isRunning(at: t), widthAnimated, !hasScrubber || positionAnimated else { return false }
        return progressLayer.animation(forKey: LoomLinearBar.widthKey) != nil && (!hasScrubber || scrubber.animation(forKey: LoomLinearBar.positionKey) != nil)
    }

    private func applyPlayback(_ p: LoomLinearOptions.Playback, container c: CGRect) {
        let t = now(), run: LoomLinearOptions.Playback
        switch player.apply(p, at: t, attached: runAttached(at: t), width: c.width, scrubber: scrubber.appliedFrame) {
        case .keep: return
        case .stop:
            if widthAnimated {
                progressLayer.removeAnimation(forKey: LoomLinearBar.widthKey)
                widthAnimated = false
            }
            if positionAnimated {
                scrubber.removeAnimation(forKey: LoomLinearBar.positionKey)
                positionAnimated = false
            }
            return
        case let .start(started): run = started
        }
        progressLayer.add(LoomLinearBar.playback("bounds.size.width", from: NSNumber(value: 0), to: NSNumber(value: Double(c.width)), run), forKey: LoomLinearBar.widthKey)
        widthAnimated = true
        if hasScrubber {
            let y = scrubber.frame.minY
            positionAnimated = true
            scrubber.add(LoomLinearBar.playback("position", from: NSValue(point: CGPoint(x: c.minX - scrubber.bounds.width / 2, y: y)), to: NSValue(point: CGPoint(x: c.maxX - scrubber.bounds.width / 2, y: y)), run), forKey: LoomLinearBar.positionKey)
        }
    }

    func revive() {
        guard player.isPlaying, let source = player.source else { return }
        applyPlayback(source, container: laidContainer)
    }

    static func playback(_ keyPath: String, from: Any, to: Any, _ p: LoomLinearOptions.Playback) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = from
        a.toValue = to
        a.duration = p.duration
        a.fillMode = .both
        a.speed = p.speed
        a.timeOffset = p.offset
        a.isAdditive = false
        if let begin = p.begin { a.beginTime = begin }
        return a
    }

    var isPlaying: Bool { player.isPlaying }
    var live: Bool { options.live }

    func scrub(_ f: CGFloat?, bounds: CGRect, scale: CGFloat) {
        scrubbing = f
        laidOut = false
        progressLayer.removeAllAnimations()
        scrubber.removeAllAnimations()
        player = LoomLinearPlayer()
        layout(bounds: bounds, scale: scale)
    }
}

extension LoomCurve {
    var timingFunctionOrLinear: CAMediaTimingFunction {
        if case let .timing(name) = kind { return timingFunction(name) }
        if case let .bezier(x1, y1, x2, y2) = kind { return CAMediaTimingFunction(controlPoints: Float(x1), Float(y1), Float(x2), Float(y2)) }
        return CAMediaTimingFunction(name: .linear)
    }
}
