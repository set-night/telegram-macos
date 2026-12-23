import AppKit
import LoomCore
import LoomCoreAnimationCA
import LoomGeometry

final class LoomReplicatorLayer: CAReplicatorLayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

final class LoomTransformLayer: CATransformLayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

public class LoomEmitterLayer: CAEmitterLayer {
    var signature: Value = .null
    var playing = true
    var burstSeconds: Double?
    public override func action(forKey event: String) -> CAAction? { NSNull() }
}

final class LoomMaskHostLayer: CALayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

final class LoomSurface {
    var replicator: LoomReplicatorLayer?
    var scene: LoomTransformLayer?
    var emitter: LoomEmitterLayer?
    var maskHost: LoomMaskHostLayer?
    var glass: LoomGlass?
    var hostedGlass: LoomHostedGlassSlot?
    var metalGlass: LoomMetalGlass?
    var metalGlassGroup: LoomMetalGlassGroup?
    var baked: CALayer?
    var glassGroup: LoomHostedGlassGroupSlot?
    var material: LoomMaterial?
    var variableBlur: LoomVariableBlur?
    var pointer: LoomPointerBinding?
    var morphology: LoomAlphaMorphology?
    var blend = ""
    var sampling = ""
    var beginTime: CGFloat = 0
    var hostChanged = false
    var childHost: CALayer? { replicator ?? scene }
    var isEmpty: Bool { replicator == nil && scene == nil && emitter == nil && maskHost == nil && glass == nil && hostedGlass == nil && metalGlass == nil && metalGlassGroup == nil && baked == nil && glassGroup == nil && material == nil && variableBlur == nil && beginTime == 0 && blend.isEmpty && sampling.isEmpty && morphology == nil && pointer == nil }
}

extension LoomLayer {
    func surfaceIfNeeded() -> LoomSurface {
        if let s = surface { return s }
        let s = LoomSurface()
        surface = s
        return s
    }

    func consumeHostChange() -> Bool {
        guard let s = surface, s.hostChanged else { return false }
        s.hostChanged = false
        return true
    }
}

extension LoomSurfaceValues {
    static func matrix(_ v: Value) -> CATransform3D? { CATransform3D(loom: v) }

    static func samplingFilters(_ name: String) -> (minify: CALayerContentsFilter, magnify: CALayerContentsFilter) {
        switch name {
        case "nearest": return (.nearest, .nearest)
        case "trilinear": return (.trilinear, .linear)
        default: return (.linear, .linear)
        }
    }

    static func applySampling(_ name: String, to layer: CALayer) {
        let filters = samplingFilters(name)
        if layer.minificationFilter != filters.minify { layer.minificationFilter = filters.minify }
        if layer.magnificationFilter != filters.magnify { layer.magnificationFilter = filters.magnify }
    }

    private static let groupBlendingKey = "allowsGroupBlending"
    private static let hasGroupBlending = CALayer.instancesRespond(to: NSSelectorFromString("setAllowsGroupBlending:"))

    static func blendThrough(_ host: CALayer) {
        guard hasGroupBlending, (host.value(forKey: groupBlendingKey) as? Bool) != false else { return }
        host.setValue(false, forKey: groupBlendingKey)
    }

    static func letBlendReachBehind(_ l: LoomLayer) {
        guard let blend = l.surface?.blend, !blend.isEmpty, let host = l.superlayer else { return }
        blendThrough(host)
    }

    static func blendFilter(_ name: String) -> Any? {
        switch LoomBlend(name) {
        case let .layer(mode)?: return mode
        case let .image(filter)?: return CIFilter(name: filter)
        case nil: return nil
        }
    }

    static func lineCap(_ s: String) -> CAShapeLayerLineCap {
        switch s {
        case "round": return .round
        case "square": return .square
        default: return .butt
        }
    }

    static func lineJoin(_ s: String) -> CAShapeLayerLineJoin {
        switch s {
        case "round": return .round
        case "bevel": return .bevel
        default: return .miter
        }
    }

    static func elementCount(_ path: CGPath?) -> Int {
        var n = 0
        path?.applyWithBlock { _ in n += 1 }
        return n
    }
}

extension Renderer {
    var limits: LoomLimits { LoomLimits.of(trust) }

    static func anchorPoint(_ e: Element) -> CGPoint {
        e.style.transformAnchor
    }

    func applySurface(_ l: LoomLayer, _ e: Element) {
        let s = e.style
        let anchor = Renderer.anchorPoint(e)
        if l.modelAnchorPoint != anchor { l.anchorPoint = anchor }
        if s.blend != (l.surface?.blend ?? "") {
            l.compositingFilter = LoomSurfaceValues.blendFilter(s.blend)
            let surface = l.surfaceIfNeeded()
            surface.blend = s.blend
            if surface.isEmpty { l.surface = nil }
            LoomSurfaceValues.letBlendReachBehind(l)
        }
        if s.sampling != (l.surface?.sampling ?? "") {
            LoomSurfaceValues.applySampling(s.sampling, to: l)
            if let hosted = l.hosted?.layer { LoomSurfaceValues.applySampling(s.sampling, to: hosted) }
            let surface = l.surfaceIfNeeded()
            surface.sampling = s.sampling
            if surface.isEmpty { l.surface = nil }
        }
        if s.alphaMorphology != .null || l.surface?.morphology != nil { applyMorphology(l, s) }
        if s.pointerTransform != .null || l.surface?.pointer != nil { bindPointer(l, e) }
        applyBackdrop(l, s)
        applyGlass(l, e)
        applyMaterial(l, e)
        applyVariableBlur(l, e)
        applyTiming(l, s)
        applyReplicator(l, e)
        applyScene(l, e)
        applyEmitter(l, e)
    }

    private func applyBackdrop(_ l: LoomLayer, _ s: ElementStyle) {
        guard let plan = LoomBackdropFilters(s.backdrop, limit: limits.blur) else {
            if l.modelHasBackgroundFilters { l.backgroundFilters = nil }
            return
        }
        var filters: [Any] = []
        if let blur = plan.blur, let f = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: blur]) { filters.append(f) }
        if let colors = plan.colors, let f = CIFilter(name: "CIColorControls", parameters: [kCIInputSaturationKey: colors.saturation, kCIInputBrightnessKey: colors.brightness]) { filters.append(f) }
        l.backgroundFilters = filters
        l.masksToBounds = true
    }

    private func applyTiming(_ l: LoomLayer, _ s: ElementStyle) {
        let clock = LoomLayerClock(scrub: s.scrub, duration: (l.keyframes ?? s.keyframes)?.duration, speed: s.speed, offset: s.timeOffset)
        if l.speed != clock.speed { l.speed = clock.speed }
        if l.timeOffset != clock.offset { l.timeOffset = clock.offset }
        let begin = s.beginTime
        if begin != (l.surface?.beginTime ?? 0) {
            l.surfaceIfNeeded().beginTime = begin
            l.beginTime = LoomLayerClock.start(begin, now: CACurrentMediaTime(), limit: limits.duration)
        }
    }

    private func applyReplicator(_ l: LoomLayer, _ e: Element) {
        let v = e.style.replicate
        guard v != .null else {
            if let r = l.surface?.replicator {
                r.removeFromSuperlayer()
                l.surface?.replicator = nil
                l.surface?.hostChanged = true
            }
            return
        }
        let surface = l.surfaceIfNeeded()
        let r: LoomReplicatorLayer
        if let existing = surface.replicator {
            r = existing
        } else {
            r = LoomReplicatorLayer()
            r.contentsScale = scale
            l.addSublayer(r)
            surface.replicator = r
            surface.hostChanged = true
        }
        r.frame = l.bounds
        let count = LoomSurfaceValues.number(v, "count", "value", default: v.asDouble.map { CGFloat($0) } ?? 1)
        r.instanceCount = count.isNaN ? 1 : Int(max(1, min(count, CGFloat(limits.replicas))))
        var t = CATransform3DIdentity
        let x = LoomSurfaceValues.number(v, "x", default: 0), y = LoomSurfaceValues.number(v, "y", default: 0)
        if x != 0 || y != 0 { t = CATransform3DTranslate(t, x, y, 0) }
        let rotation = LoomSurfaceValues.number(v, "rotation", default: 0)
        if rotation != 0 { t = CATransform3DRotate(t, rotation * .pi / 180, 0, 0, 1) }
        let s = LoomSurfaceValues.number(v, "scale", default: 1)
        if s != 1 { t = CATransform3DScale(t, s, s, 1) }
        r.instanceTransform = t
        r.instanceDelay = CFTimeInterval(LoomSurfaceValues.number(v, "delay", default: 0))
        r.instanceAlphaOffset = Float(LoomSurfaceValues.number(v, "opacity", "alpha", default: 0))
    }

    private func applyScene(_ l: LoomLayer, _ e: Element) {
        guard e.kind == .scene3D, e.style.scene3d == .null else { return }
        let surface = l.surfaceIfNeeded()
        let scene: LoomTransformLayer
        if let existing = surface.scene {
            scene = existing
        } else {
            scene = LoomTransformLayer()
            l.addSublayer(scene)
            surface.scene = scene
            surface.hostChanged = true
        }
        scene.frame = l.bounds
        l.sublayerTransform = CATransform3D(LoomSceneProjection.transform(e.style.transform))
    }

    private func applyEmitter(_ l: LoomLayer, _ e: Element) {
        let options = LoomParticleOptions(e)
        guard let kind = LoomEmitterKind(options, of: e, bounded: effectBudget != nil) else {
            if let em = l.surface?.emitter {
                em.removeFromSuperlayer()
                l.surface?.emitter = nil
            }
            return
        }
        let surface = l.surfaceIfNeeded()
        let dustMode: LoomMediaDustLayer.Mode? = kind == .cells ? nil : kind == .stationaryDust ? .stationary : .moving
        if let old = surface.emitter, (old as? LoomMediaDustLayer)?.mode != dustMode {
            old.removeFromSuperlayer()
            surface.emitter = nil
        }
        if let dustMode {
            applyMediaDust(l, surface, mode: dustMode, revealed: options.isRevealed)
            return
        }
        let emitter: LoomEmitterLayer
        if let existing = surface.emitter {
            emitter = existing
        } else {
            emitter = LoomEmitterLayer()
            l.addSublayer(emitter)
            surface.emitter = emitter
            particleEmitters.add(emitter)
            if dustFrozen { SpoilerDust.freeze(emitter, true) }
        }
        emitter.frame = l.bounds
        let area = options.area(in: l.bounds.size)
        emitter.emitterPosition = area.center
        emitter.emitterSize = area.size
        emitter.emitterShape = CAEmitterLayerEmitterShape(rawValue: options.shape)
        emitter.emitterMode = CAEmitterLayerEmitterMode(rawValue: options.mode)
        emitter.renderMode = CAEmitterLayerRenderMode(rawValue: options.renderMode)
        let playing = options.isPlaying
        let specs = options.specs
        let colors = specs.map { theme.color(options.color($0) ?? e.style.foreground, default: "white") }
        let keyframes = LoomParticleColors.keyframes(options, theme: theme)
        let resolved = String(describing: (colors.map { $0.components ?? [] }, keyframes))
        let signature: Value = .list([LoomParticleOptions.unplaced(e.style.particles), .string(e.style.image), .string(resolved)])
        guard emitter.signature != signature else {
            if emitter.playing != playing {
                emitter.playing = playing
                burst(emitter, seconds: emitter.burstSeconds)
            }
            return
        }
        emitter.signature = signature
        let asked = specs.map { options.cell($0) }
        let run = LoomEmitterRun(asked, duration: options.duration, limits: limits, budget: effectBudget)
        let cells = asked.indices.map { cell(asked[$0], run.cells[$0], color: colors[$0]) }
        if LoomParticleColors.apply(keyframes, to: emitter) {
            LoomParticleColors.start(keyframes, on: cells)
        } else {
            LoomParticleColors.approximate(keyframes, on: cells)
        }
        emitter.emitterCells = cells
        emitter.beginTime = CACurrentMediaTime()
        emitter.playing = playing
        emitter.burstSeconds = run.seconds
        burst(emitter, seconds: run.seconds)
    }

    static let burstKey = "loom.burst"

    private func burst(_ emitter: LoomEmitterLayer, seconds: Double?) {
        emitter.removeAnimation(forKey: Renderer.burstKey)
        let birth = LoomEmitterBirth(playing: emitter.playing, seconds: seconds)
        emitter.birthRate = birth.rate
        guard let duration = birth.burst else { return }
        if effectBudget != nil, !emitterGate.take((hostView as? LoomView)?.userActions ?? 0) { return }
        let a = CABasicAnimation(keyPath: "birthRate")
        a.fromValue = 1
        a.toValue = 1
        a.duration = duration
        a.isRemovedOnCompletion = true
        emitter.add(a, forKey: Renderer.burstKey)
    }

    private func applyMediaDust(_ l: LoomLayer, _ surface: LoomSurface, mode: LoomMediaDustLayer.Mode, revealed: Bool) {
        let dust: LoomMediaDustLayer
        let created: Bool
        if let existing = surface.emitter as? LoomMediaDustLayer {
            dust = existing
            created = false
        } else {
            dust = LoomMediaDustLayer(mode: mode)
            dust.windowFrozen = dustFrozen
            l.addSublayer(dust)
            surface.emitter = dust
            mediaDust.add(dust)
            created = true
        }
        dust.layout(in: l.bounds, particles: trust == .untrusted ? limits.particles : nil)
        dust.setRevealed(revealed, animated: !created)
        if created { cutMediaDust(dust) }
    }

    func cutMediaDust() {
        for d in mediaDust.allObjects { cutMediaDust(d) }
    }

    private func cutMediaDust(_ dust: LoomMediaDustLayer) {
        guard dust.mode == .moving, let host = dust.superlayer as? LoomLayer, let e = host.owner else { return }
        var rects: [(CGRect, CGFloat)] = []
        func collect(_ x: Element) {
            for c in x.children {
                if c.kind.isTransparent {
                    collect(c)
                } else if let cl = c.renderObject as? CALayer, cl.superlayer === host, !cl.isHidden {
                    rects.append((cl.frame, cl.cornerRadius))
                }
            }
        }
        collect(e)
        dust.cut(rects)
    }

    private func cell(_ asked: LoomParticleCell, _ run: LoomEmitterRun.Cell, color: CGColor) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.birthRate = run.birthRate
        c.lifetime = run.lifetime
        c.lifetimeRange = run.lifetimeRange
        c.velocity = asked.velocity
        c.velocityRange = asked.velocityRange
        c.emissionLongitude = asked.direction
        c.emissionRange = asked.spread
        c.spin = asked.spin
        c.spinRange = asked.spinRange
        c.scale = asked.scale
        c.scaleRange = asked.scaleRange
        c.scaleSpeed = asked.scaleSpeed
        c.alphaSpeed = Float(asked.alphaSpeed)
        c.alphaRange = Float(asked.alphaRange)
        c.xAcceleration = asked.xAcceleration
        c.yAcceleration = asked.yAcceleration
        c.color = color
        let range = Float(asked.colorRange)
        c.redRange = range
        c.greenRange = range
        c.blueRange = range
        c.contents = particleImage(asked)
        c.contentsScale = scale
        return c
    }

    private func particleImage(_ cell: LoomParticleCell) -> CGImage? { Renderer.particleImage(cell, theme: theme, scale: scale) }

    static func particleImage(_ cell: LoomParticleCell, theme: LoomTheme, scale: CGFloat) -> CGImage? {
        guard !cell.image.isEmpty else { return dot(size: cell.size, scale: scale) }
        return theme.images?(cell.image) ?? ImageLayer.render(cell.image, size: CGSize(width: cell.size, height: cell.size), color: LoomTheme.rgb(0xFFFFFF), scale: scale, weight: nil)
    }

    static func dot(size: CGFloat, scale: CGFloat) -> CGImage? {
        let px = max(1, Int(size * scale))
        guard let bitmap = LoomBitmap(width: px, height: px, space: LoomRasterSpace.sRGB) else { return nil }
        let ctx = bitmap.context
        ctx.setFillColor(LoomTheme.rgb(0xFFFFFF))
        ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: px, height: px))
        return bitmap.makeImage()
    }

    func maskHost(_ l: LoomLayer) -> CALayer {
        let surface = l.surfaceIfNeeded()
        let host = surface.maskHost ?? LoomMaskHostLayer()
        surface.maskHost = host
        LoomCaptureMask.install(host, on: l)
        return host
    }

    func resetSurface(_ l: LoomLayer) {
        if let s = l.surface {
            if s.pointer != nil { unbindPointer(l) }
            if !s.sampling.isEmpty {
                LoomSurfaceValues.applySampling("", to: l)
                if let hosted = l.hosted?.layer { LoomSurfaceValues.applySampling("", to: hosted) }
            }
            s.replicator?.removeFromSuperlayer()
            s.scene?.removeFromSuperlayer()
            s.emitter?.removeFromSuperlayer()
            if let g = s.glass { recycleGlass(g) }
            if let h = s.hostedGlass { recycleHostedGlass(h) }
            if let m = s.metalGlass { recycleMetalGlass(m, from: l) }
            if let m = s.metalGlassGroup { recycleMetalGlassGroup(m, from: l) }
            s.baked?.removeFromSuperlayer()
            if let g = s.glassGroup { recycleGlassGroup(g) }
            if let m = s.material { recycleMaterial(m) }
            if s.morphology != nil { l.shouldRasterize = false }
            s.variableBlur?.layer.removeFromSuperlayer()
            l.surface = nil
        }
        let center = CGPoint(x: 0.5, y: 0.5)
        if l.modelAnchorPoint != center { l.anchorPoint = center }
        if l.modelHasCompositingFilter { l.compositingFilter = nil }
        if l.modelHasBackgroundFilters { l.backgroundFilters = nil }
        if l.speed != 1 { l.speed = 1 }
        if l.timeOffset != 0 { l.timeOffset = 0 }
        if l.beginTime != 0 { l.beginTime = 0 }
        if l.modelHasSublayerTransform { l.sublayerTransform = CATransform3DIdentity }
    }
}

@objc private protocol EmitterBehaviorFactory {
    @objc(behaviorWithType:) func makeEmitterBehavior(_ type: NSString) -> NSObject?
}

public extension CAEmitterCell {
    func setColorsOverLife(_ colors: [CGColor]) {
        guard let behavior = SpoilerDust.behavior("colorOverLife") else { return }
        behavior.setValue(colors, forKey: "colors")
        setValue([behavior], forKey: "emitterBehaviors")
    }
}

public enum SpoilerDust {
    static let hideDuration = LoomTextDust.hideDuration
    static let revealDuration = LoomTextDust.revealDuration

    static let speckle: CGImage? = {
        let data = SpoilerDustPlan.specklePixels()
        guard let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2), let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: 8, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()

    static func behavior(_ type: String) -> NSObject? {
        guard let cls = NSClassFromString("CAEmitterBehavior") else { return nil }
        return (cls as AnyObject).makeEmitterBehavior?(type as NSString)
    }

    public static func make() -> CAEmitterLayer {
        let layer = CAEmitterLayer()
        layer.anchorPoint = .zero
        layer.emitterPosition = .zero
        layer.emitterSize = CGSize(width: 1, height: 1)
        install(LoomTextDust.emitter, on: layer)
        return layer
    }

    static func install(_ emitter: LoomDustEmitter, on layer: CAEmitterLayer, color: CGColor? = nil) {
        let cell = CAEmitterCell()
        if let color { cell.color = color }
        cell.contents = speckle
        cell.contentsScale = CGFloat(LoomDustEmitter.speck.contentsScale)
        cell.emissionRange = .pi * 2
        cell.lifetime = Float(emitter.lifetime)
        cell.scale = CGFloat(LoomDustEmitter.speck.scale)
        cell.velocityRange = CGFloat(emitter.speedRange)
        cell.name = "dustCell"
        cell.alphaRange = 1
        cell.setValue("point", forKey: "particleType")
        cell.setValue(emitter.mass, forKey: "mass")
        cell.setValue(emitter.massRange, forKey: "massRange")
        layer.masksToBounds = true
        layer.allowsGroupOpacity = true
        layer.lifetime = 1
        layer.seed = arc4random()
        layer.emitterShape = CAEmitterLayerEmitterShape(rawValue: emitter.shape)
        layer.emitterCells = [cell]
        let behaviors = emitter.behaviors.compactMap { plan -> NSObject? in
            guard let made = behavior(plan.type) else { return nil }
            for setting in plan.settings { made.setValue(setting.amount.object, forKey: setting.key) }
            return made
        }
        guard behaviors.count == emitter.behaviors.count else { return }
        layer.setValue(behaviors, forKey: "emitterBehaviors")
        for setting in emitter.tuning { layer.setValue(setting.amount.object, forKeyPath: "emitterBehaviors.\(setting.key)") }
    }

    public static func update(_ layer: CAEmitterLayer, rect: CGRect, color: CGColor) {
        let planned = SpoilerDustPlan.wordUpdate(for: rect)
        update(layer, rect: rect, color: color, wordRects: [planned.wordRect], birthRate: planned.birthRate)
    }

    public static func update(_ layer: CAEmitterLayer, rect: CGRect, color: CGColor, wordRects: [CGRect], birthRate: Float) {
        if layer.frame != rect { layer.frame = rect }
        layer.setValue(wordRects.map(NSValue.init(rect:)), forKey: "emitterRects")
        if layer.value(forKey: "emitterBehaviors") != nil { pull(layer, over: rect.size) }
        layer.emitterCells?.first?.color = color
        self.birthRate(birthRate, on: layer)
    }

    static func birthRate(_ rate: Float, on layer: CAEmitterLayer) {
        guard let cell = layer.emitterCells?.first else { return }
        cell.birthRate = rate
        layer.emitterCells = [cell]
    }

    static func pull(_ layer: CAEmitterLayer, over size: CGSize) {
        let attractor = SpoilerDustPlan.attractor(for: size)
        layer.setValue(attractor.radius, forKeyPath: "emitterBehaviors.fingerAttractor.radius")
        layer.setValue(attractor.falloff, forKeyPath: "emitterBehaviors.fingerAttractor.falloff")
    }

    static func wander(_ layer: CAEmitterLayer, along path: LoomDustWander, through points: [CGPoint]) {
        let key = "emitterBehaviors.\(path.attractor)"
        let falloff = CABasicAnimation(keyPath: "\(key).falloff")
        falloff.duration = LoomDustWander.falloff.duration
        falloff.fromValue = LoomDustWander.falloff.from
        falloff.toValue = LoomDustWander.falloff.to
        falloff.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let position = CAKeyframeAnimation(keyPath: "\(key).position")
        position.duration = LoomDustWander.duration
        position.calculationMode = .discrete
        position.values = points.map(NSValue.init(point:))
        for animation in [falloff, position] as [CAPropertyAnimation] {
            animation.beginTime = 0
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            animation.autoreverses = true
            animation.repeatCount = .infinity
            layer.add(animation, forKey: animation.keyPath)
        }
    }

    public static func freeze(_ layer: CALayer, _ frozen: Bool) {
        guard let step = SpoilerDustPlan.freezeStep(
            frozen: frozen,
            currentlyFrozen: layer.speed == 0,
            currentLocalTime: layer.convertTime(CACurrentMediaTime(), from: nil),
            currentOffset: layer.timeOffset
        ) else { return }
        switch step {
        case let .pause(speed, timeOffset):
            layer.speed = speed
            layer.timeOffset = timeOffset
        case let .resetBeforeResume(pausedOffset, speed, timeOffset, beginTime):
            layer.speed = speed
            layer.timeOffset = timeOffset
            layer.beginTime = beginTime
            layer.beginTime = SpoilerDustPlan.resumedBeginTime(
                localTimeAfterReset: layer.convertTime(CACurrentMediaTime(), from: nil),
                pausedOffset: pausedOffset
            )
        }
    }

    static func fade(_ layer: CALayer, from: Float, to: Float, duration: Double, curve: CAMediaTimingFunctionName) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: curve)
        a.isRemovedOnCompletion = false
        a.fillMode = .forwards
        layer.opacity = to
        layer.add(a, forKey: "opacity")
    }
}

private extension LoomDustEmitter.Amount {
    var object: Any {
        switch self {
        case let .number(value): return value
        case let .whole(value): return value
        case let .flag(value): return value
        case let .numbers(values): return values
        case let .text(value): return value
        case let .point(value): return NSValue(point: value)
        }
    }
}

enum LoomParticleColors {
    static let behaviorsKey = "emitterBehaviors"
    static let channels: [(keyPath: String, value: (LoomParticleColorKeyframe) -> CGFloat)] = [
        ("color.red", { $0.red }), ("color.green", { $0.green }), ("color.blue", { $0.blue }), ("color.alpha", { $0.alpha })
    ]

    static func keyframes(_ options: LoomParticleOptions, theme: LoomTheme) -> [LoomParticleColorKeyframe] {
        let refs = options.colors
        return LoomParticleColorKeyframe.borrowingColors(zip(refs, options.colorTimes(refs.count)).map { ref, time in
            let color = theme.color(ref, default: "white")
            let rgb = color.converted(to: LoomRasterSpace.sRGB, intent: .defaultIntent, options: nil)?.components ?? [1, 1, 1, color.alpha]
            let c = rgb.count >= 4 ? rgb : [1, 1, 1, color.alpha]
            return LoomParticleColorKeyframe(time: CGFloat(time), red: c[0], green: c[1], blue: c[2], alpha: c[3])
        })
    }

    static func behavior() -> NSObject? { SpoilerDust.behavior("valueOverLife") }

    static func apply(_ frames: [LoomParticleColorKeyframe], to emitter: CAEmitterLayer) -> Bool {
        guard !frames.isEmpty else {
            if emitter.value(forKey: behaviorsKey) != nil { emitter.setValue(nil, forKey: behaviorsKey) }
            return true
        }
        let locations = frames.map { Double($0.time) }
        var behaviors: [NSObject] = []
        for channel in channels {
            guard let b = behavior() else {
                emitter.setValue(nil, forKey: behaviorsKey)
                return false
            }
            b.setValue(channel.keyPath, forKey: "keyPath")
            b.setValue(frames.map { Double(channel.value($0)) }, forKey: "values")
            b.setValue(locations, forKey: "locations")
            behaviors.append(b)
        }
        emitter.setValue(behaviors, forKey: behaviorsKey)
        return true
    }

    static func start(_ frames: [LoomParticleColorKeyframe], on cells: [CAEmitterCell]) {
        guard let first = frames.first else { return }
        for c in cells { reset(c, to: first) }
    }

    private static func reset(_ c: CAEmitterCell, to frame: LoomParticleColorKeyframe) {
        c.color = CGColor(colorSpace: LoomRasterSpace.sRGB, components: [frame.red, frame.green, frame.blue, frame.alpha])
        c.redRange = 0
        c.greenRange = 0
        c.blueRange = 0
        c.alphaRange = 0
        c.redSpeed = 0
        c.greenSpeed = 0
        c.blueSpeed = 0
        c.alphaSpeed = 0
    }

    static func approximate(_ frames: [LoomParticleColorKeyframe], on cells: [CAEmitterCell]) {
        guard let (first, last) = LoomParticleColorKeyframe.ramp(frames) else { return }
        for c in cells {
            reset(c, to: first)
            guard let speeds = first.speeds(to: last, lifetime: c.lifetime) else { continue }
            c.redSpeed = speeds.red
            c.greenSpeed = speeds.green
            c.blueSpeed = speeds.blue
            c.alphaSpeed = speeds.alpha
        }
    }
}

extension LoomCubeState {
    func transform(face index: Int, at progress: CGFloat, in box: CGRect) -> CATransform3D {
        CATransform3D(LoomCubeGeometry.transform(state: self, face: index, at: progress, in: box))
    }
}

extension Renderer {
    static let cubeSettleCurve = CAMediaTimingFunction(name: .easeInEaseOut)
    static let cubeFadeCurve = CAMediaTimingFunction(name: .easeOut)
    static let cubePerspective = CATransform3D(LoomCubeGeometry.perspective)

    static func cubeContainer(of e: Element) -> Element? {
        LoomCubeGeometry.container(of: e)
    }

    static func cubeFaces(of container: Element) -> [Element] {
        LoomCubeGeometry.faces(of: container)
    }

    static func cubeFace(of e: Element) -> (container: Element, index: Int)? {
        LoomCubeGeometry.face(of: e)
    }

    static func cubeFaceTransform(index: Int, width: CGFloat, direction: CGFloat) -> CATransform3D {
        CATransform3D(LoomCubeGeometry.faceTransform(index: index, width: width, direction: direction))
    }

    static func cubeSublayerTransform(progress: CGFloat, direction: CGFloat, half: CGFloat) -> CATransform3D {
        CATransform3D(LoomCubeGeometry.sublayerTransform(progress: progress, direction: direction, half: half))
    }

    static func cubePivoted(_ t: CATransform3D, dx: CGFloat, dy: CGFloat) -> CATransform3D {
        CATransform3D(LoomCubeGeometry.pivoted(LoomTransform3D(t), dx: dx, dy: dy))
    }

    private static func cubeBoxOffset(_ state: LoomCubeState, center: CGPoint) -> CGVector {
        let offset = LoomCubeGeometry.boxOffset(state, center: center)
        return CGVector(dx: offset.dx, dy: offset.dy)
    }

    func applyCube(_ e: Element, _ l: LoomLayer) {
        let id = ObjectIdentifier(l)
        let previous = cubes[id]
        guard let state = LoomCubeState(e.style.cube) else {
            if previous != nil {
                endCube(l)
                for element in Renderer.cubeFaces(of: e) {
                    guard let face = element.renderObject as? LoomLayer else { continue }
                    face.transform = CATransform3DIdentity
                    face.opacity = Float(element.style.opacity)
                    face.isDoubleSided = !element.style.hidesBackface
                }
            }
            return
        }
        let half = (state.box?.width ?? l.bounds.width) / 2
        let offset = Renderer.cubeBoxOffset(state, center: CGPoint(x: l.bounds.midX, y: l.bounds.midY))
        let settling = state.shouldSettle(from: previous)
        let sublayer = Renderer.cubePivoted(Renderer.cubeSublayerTransform(progress: state.progress, direction: state.direction, half: half), dx: offset.dx, dy: offset.dy)
        if !CATransform3DEqualToTransform(l.sublayerTransform, sublayer) { l.sublayerTransform = sublayer }
        if settling {
            let from = previous ?? 0
            cubeSettles[id] = from
            let start = Renderer.cubePivoted(Renderer.cubeSublayerTransform(progress: from, direction: state.direction, half: half), dx: offset.dx, dy: offset.dy)
            let settle = CABasicAnimation(keyPath: "sublayerTransform")
            settle.fromValue = NSValue(caTransform3D: start)
            settle.toValue = NSValue(caTransform3D: sublayer)
            settle.duration = 0.25
            settle.timingFunction = Renderer.cubeSettleCurve
            l.add(settle, forKey: "cube")
        } else if !state.settle {
            l.removeAnimation(forKey: "cube")
        }
        cubes[id] = state.progress
        for (i, c) in Renderer.cubeFaces(of: e).enumerated() {
            if let face = c.renderObject as? LoomLayer { applyCubeFace(index: i, face, state, animated: settling, from: previous) }
        }
    }

    func endCube(_ l: LoomLayer) {
        cubes[ObjectIdentifier(l)] = nil
        l.removeAnimation(forKey: "cube")
        l.sublayerTransform = CATransform3DIdentity
    }

    func applyCubeFace(_ e: Element, _ l: LoomLayer) {
        guard let (p, i) = Renderer.cubeFace(of: e), let state = LoomCubeState(p.style.cube) else { return }
        applyCubeFace(index: i, l, state, animated: false, from: nil)
    }

    private func applyCubeFace(index: Int, _ l: LoomLayer, _ state: LoomCubeState, animated: Bool, from previous: CGFloat?) {
        if l.isDoubleSided { l.isDoubleSided = false }
        let offset = Renderer.cubeBoxOffset(state, center: l.position)
        let t = Renderer.cubePivoted(Renderer.cubeFaceTransform(index: index, width: state.box?.width ?? l.bounds.width, direction: state.direction), dx: offset.dx, dy: offset.dy)
        let opacity = state.faceOpacity(index, at: state.progress)
        if !CATransform3DEqualToTransform(l.transform, t) { l.transform = t }
        let from = previous.map { state.faceOpacity(index, at: $0) } ?? opacity
        if l.modelOpacity != opacity { l.opacity = opacity }
        if animated, from != opacity {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = from
            fade.toValue = opacity
            fade.duration = 0.25
            fade.timingFunction = Renderer.cubeFadeCurve
            l.add(fade, forKey: "cubeFade")
        }
    }
}

public enum LoomLayerSnapshot {
    public static func image(of layer: CALayer, native: (scale: CGFloat, space: CGColorSpace)? = nil) -> CGImage? {
        let size = layer.bounds.size
        let scale = native?.scale ?? max(1, layer.contentsScale)
        guard let context = bitmap(size, scale: scale, nativeSpace: native?.space) else { return nil }
        if native != nil {
            layer.render(in: context)
            return context.makeImage()
        }
        if layer.isGeometryFlipped || layer.contentsAreFlipped() {
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        draw(layer, in: context, scale: scale)
        CATransaction.commit()
        return context.makeImage()
    }

    public static func frame(of layer: CALayer, relativeTo root: CALayer) -> CGRect {
        if let displayed = layer.presentation(), let displayedRoot = root.presentation() {
            return displayed.convert(displayed.bounds, to: displayedRoot)
        }
        return layer.convert(layer.bounds, to: root)
    }

    public static func opacity(of layer: CALayer, relativeTo root: CALayer) -> CGFloat {
        var result: CGFloat = 1
        var ancestor: CALayer? = layer
        while let current = ancestor, current !== root {
            if current.isHidden { return 0 }
            result *= CGFloat(current.presentation()?.opacity ?? current.opacity)
            ancestor = current.superlayer
        }
        return result
    }

    public static func image(of layers: [CALayer], in rect: CGRect, relativeTo root: CALayer, scale: CGFloat) -> CGImage? {
        guard let context = bitmap(rect.size, scale: scale) else { return nil }
        var hasContent = false
        for layer in orderedSiblingLayers(layers) {
            let frame = frame(of: layer, relativeTo: root)
            let opacity = opacity(of: layer, relativeTo: root)
            guard opacity > 0, frame.intersects(rect), let image = image(of: layer) else { continue }
            let drawRect = LoomLayerSnapshotPlan.drawRect(frame: frame, in: rect)
            context.setAlpha(opacity)
            context.draw(image, in: drawRect)
            hasContent = true
        }
        return hasContent ? context.makeImage() : nil
    }

    public static func containsMask(_ layer: CALayer) -> Bool {
        if layer.mask != nil { return true }
        return layer.sublayers?.contains(where: containsMask) ?? false
    }

    private static func bitmap(_ size: CGSize, scale: CGFloat, nativeSpace: CGColorSpace? = nil) -> CGContext? {
        guard let metrics = LoomLayerSnapshotPlan.pixelMetrics(size: size, scale: scale, usesNativeSpace: nativeSpace != nil) else { return nil }
        let bgra = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let context = CGContext(data: nil, width: metrics.width, height: metrics.height, bitsPerComponent: 8, bytesPerRow: metrics.bytesPerRow,
                                space: nativeSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: nativeSpace == nil ? CGImageAlphaInfo.premultipliedLast.rawValue : bgra)
        context?.scaleBy(x: scale, y: scale)
        return context
    }

    private static func draw(_ layer: CALayer, in context: CGContext, scale: CGFloat, documentOrigin: CGPoint? = nil) {
        let document = documentOrigin != nil
        guard document || containsMask(layer) else {
            renderAlone(layer, in: context)
            return
        }
        if let text = layer as? TextLayer, text.showingOneImage({ draw(text, in: context, scale: scale, documentOrigin: documentOrigin) }) { return }
        context.saveGState()
        switch LoomLayerSnapshotPlan.clip(masksToBounds: layer.masksToBounds, cornerRadius: layer.cornerRadius) {
        case .none: break
        case .bounds: context.clip(to: layer.bounds)
        case let .rounded(radius):
            context.addPath(CGPath(roundedRect: layer.bounds, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
        }
        if let mask = layer.mask, let image = maskImage(mask, owner: layer, scale: scale) {
            context.clip(to: layer.bounds, mask: image)
        }
        if let documentOrigin, let text = layer as? TextLayer, let box = text.box, let layout = text.snapshotParagraph {
            let origin = TextLayer.origin(box, bounds: text.bounds, inset: text.inset, align: text.align)
            context.translateBy(x: -documentOrigin.x, y: -documentOrigin.y)
            layout.draw(in: context, at: CGPoint(x: origin.x + documentOrigin.x, y: origin.y + documentOrigin.y))
            context.restoreGState()
            return
        }
        let shown = (layer.sublayers ?? []).filter { !$0.isHidden }
        shown.forEach { $0.isHidden = true }
        context.saveGState()
        if document && layer.contents != nil && !layer.contentsAreFlipped() {
            context.translateBy(x: 0, y: 2 * layer.bounds.midY)
            context.scaleBy(x: 1, y: -1)
        }
        renderAlone(layer, in: context)
        context.restoreGState()
        shown.forEach { $0.isHidden = false }
        flipSublayers(of: layer, in: context)
        for sublayer in ordered(shown) {
            place(sublayer, in: context, scale: scale, documentOrigin: documentOrigin)
        }
        context.restoreGState()
    }

    private static func renderAlone(_ layer: CALayer, in context: CGContext) {
        let opacity = layer.opacity
        if opacity != 1 { layer.opacity = 1 }
        LoomView.renderLayerWithoutMask(layer, in: context)
        if opacity != 1 { layer.opacity = opacity }
    }

    private static func flipSublayers(of layer: CALayer, in context: CGContext) {
        guard layer.isGeometryFlipped else { return }
        context.translateBy(x: 0, y: layer.bounds.minY + layer.bounds.maxY)
        context.scaleBy(x: 1, y: -1)
    }

    private static func orderedSiblingLayers(_ layers: [CALayer]) -> [CALayer] {
        let included = Set(layers.map { ObjectIdentifier($0) })
        var visited = Set<ObjectIdentifier>()
        var result: [CALayer] = []
        for layer in layers {
            guard let parent = layer.superlayer, visited.insert(ObjectIdentifier(parent)).inserted else { continue }
            let siblings = (parent.sublayers ?? []).filter { included.contains(ObjectIdentifier($0)) }
            result.append(contentsOf: ordered(siblings))
        }
        return result
    }

    private static func ordered(_ layers: [CALayer]) -> [CALayer] {
        let indices = LoomLayerSnapshotPlan.orderedIndices(zPositions: layers.map { Double($0.zPosition) })
        return indices.map { layers[$0] }
    }

    private static func place(_ layer: CALayer, in context: CGContext, scale: CGFloat, documentOrigin: CGPoint? = nil) {
        let document = documentOrigin != nil
        guard !layer.isHidden, layer.opacity > 0 else { return }
        context.saveGState()
        context.translateBy(x: layer.position.x, y: layer.position.y)
        if CATransform3DIsAffine(layer.transform) {
            context.concatenate(CATransform3DGetAffineTransform(layer.transform))
        }
        let origin = LoomLayerSnapshotPlan.origin(of: layer.bounds, anchor: layer.anchorPoint)
        context.translateBy(x: origin.x, y: origin.y)
        let cutout = document && (layer as? LoomLayer)?.surface?.blend == "sourceOut"
        if cutout {
            context.clip(to: layer.bounds)
            context.setBlendMode(.sourceOut)
        }
        let shadow = LoomLayerSnapshotPlan.shadow(inDocument: document, hasPath: layer.shadowPath != nil, opacity: layer.shadowOpacity, offset: layer.shadowOffset, radius: layer.shadowRadius, scale: scale)
        if let shadow, let color = layer.shadowColor {
            context.setShadow(offset: shadow.offset, blur: shadow.blur, color: color.copy(alpha: color.alpha * CGFloat(layer.shadowOpacity)))
        }
        let grouped = LoomLayerSnapshotPlan.groups(opacity: layer.opacity, cutsOut: cutout, castsShadow: shadow != nil, drawsParagraph: (layer as? TextLayer)?.snapshotParagraph != nil)
        if grouped {
            context.setAlpha(CGFloat(layer.opacity))
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        draw(layer, in: context, scale: scale, documentOrigin: documentOrigin)
        if grouped {
            context.endTransparencyLayer()
        }
        context.restoreGState()
    }

    private static func maskImage(_ mask: CALayer, owner: CALayer, scale: CGFloat) -> CGImage? {
        let bounds = owner.bounds
        guard let context = bitmap(bounds.size, scale: scale) else { return nil }
        context.translateBy(x: -bounds.minX, y: -bounds.minY)
        flipSublayers(of: owner, in: context)
        place(mask, in: context, scale: scale)
        return alphaImage(context)
    }

    private static func alphaImage(_ context: CGContext) -> CGImage? {
        let width = context.width, height = context.height, stride = context.bytesPerRow
        guard height > 0, let data = context.makeImage()?.dataProvider?.data as Data?,
              let alpha = LoomLayerSnapshotPlan.extractAlphaChannel(from: [UInt8](data), width: width, height: height, bytesPerRow: stride),
              let provider = CGDataProvider(data: Data(alpha) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

public extension LoomLayerSnapshot {
    static func image(of host: LoomLayerHost, space: CGColorSpace = CGColorSpaceCreateDeviceRGB()) -> CGImage? {
        if host.hasPendingUpdate { host.updateNow() }
        let size = host.size
        let scale = host.scale
        guard LoomLayerSnapshotPlan.fits(size: size, scale: scale),
              let context = bitmap(size, scale: scale, nativeSpace: space) else { return nil }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        render(host, in: context)
        return context.makeImage()
    }

    static func render(_ host: LoomLayerHost, in context: CGContext, at origin: CGPoint = .zero) {
        if host.hasPendingUpdate { host.updateNow() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        context.saveGState()
        context.translateBy(x: origin.x, y: origin.y)
        draw(host.layer, in: context, scale: host.scale, documentOrigin: origin)
        context.restoreGState()
        CATransaction.commit()
    }
}

private extension TextLayer {
    var snapshotParagraph: LoomTextKitParagraph? {
        guard let box, let paragraph = box.nativeParagraph, box.hostContentFilter == nil, box.hostDecoration == nil,
              box.spoilers.isEmpty, box.emojis.isEmpty, selection == nil else { return nil }
        return paragraph
    }
}

public extension NSView {
    func snapshotLayers() -> CGImage? {
        guard let layer else { return nil }
        let scale = backingScaleFactor
        let size = CGSize(width: (bounds.width * scale).rounded() / scale, height: (bounds.height * scale).rounded() / scale)
        return LoomRaster.image(in: CGRect(origin: .zero, size: size), scale: scale) { context in
            displayLayersForSnapshot()
            layer.render(in: context)
        }
    }

    var backingScaleFactor: CGFloat {
        window == nil ? System.backingScale : convertToBacking(CGSize(width: 1, height: 1)).width
    }

    var background: CGColor {
        get {
            if let view = self as? LoomBackgroundColorView {
                return view.backgroundColor
            }
            return layer?.backgroundColor ?? .white
        }
        set {
            if let view = self as? LoomBackgroundColorView {
                view.backgroundColor = newValue
            } else {
                layer?.backgroundColor = newValue
            }
        }
    }
}

extension FireTimerLayer.Palette {
    static func components(_ color: CGColor) -> SIMD4<Double>? {
        guard let n = NSColor(cgColor: color)?.usingType(.componentBased), n.numberOfComponents >= 3 else { return nil }
        return SIMD4(Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent), Double(n.alphaComponent))
    }
}

extension StoryRingLayer {
    var ringLayer: CALayer { layers.ring }
}

#if (DEBUG || LOOM_BENCH) && os(macOS)
extension LoomGPUIOverlay {
    func showUnsupportedBorder() {
        borderColor = NSColor.magenta.cgColor
        borderWidth = 2
    }
}

struct GPUIMirrorLayers {
    let model: CALayer
    var shown: CALayer

    init(_ layer: CALayer) {
        model = layer
        shown = layer
    }

    var filterName: String? {
        model.compositingFilter.map { ($0 as? String) ?? ($0 as? CIFilter)?.name ?? "" }
    }

    var motionReach: LoomMotionReach {
        LoomMotionReach((model.animationKeys() ?? []).lazy.map { LoomMotionTrack(self.model.animation(forKey: $0)) })
    }
}

struct GPUILayerCorners {
    let radius: CGFloat
    let mask: CACornerMask
    let isContinuous: Bool

    init(_ layer: CALayer, radius: CGFloat) {
        self.radius = radius
        mask = radius > 0 ? layer.maskedCorners : CACornerMask(rawValue: 15)
        isContinuous = radius > 0 && layer.loomContinuousCorners
    }
}

extension GPUILayerState {
    convenience init(_ layer: CALayer, colors: GPUIColors) {
        self.init(layers: GPUIMirrorLayers(layer), colors: colors)
    }

    var layer: CALayer { layers.model }
    var shown: CALayer { layers.shown }
    var maskedCorners: CACornerMask { corners.mask }
}

extension GPUILayerGeometry {
    init(_ layer: CALayer, isTransformLayer: Bool) {
        self.init()
        bounds = layer.bounds
        anchor = layer.anchorPoint
        position = layer.position
        zPosition = layer.zPosition
        isFlipped = layer.isGeometryFlipped
        self.isTransformLayer = isTransformLayer
        transform = LoomTransform3D(layer.transform)
        sublayerTransform = LoomTransform3D(layer.sublayerTransform)
        let plain = transformIsIdentity && sublayerTransformIsIdentity && !isTransformLayer
        anchorZ = plain ? 0 : layer.anchorPointZ
        isDoubleSided = plain || layer.isDoubleSided
    }
}

final class GPUILayerContents {
    let value: AnyObject
    let image: CGImage?
    let isSurface: Bool
    let rect: CGRect
    let center: CGRect
    let gravity: LoomGravity
    let scale: CGFloat
    var isPrepared = false
    var isRastered = false

    var fills: Bool { gravity == .resize }

    struct Surface {
        fileprivate let value: IOSurface
        var generation: UInt64 { UInt64(value.seed) + 1 }
        var pixels: CGSize { CGSize(width: value.width, height: value.height) }
    }

    var surface: Surface? {
        guard isSurface, let surface = value as? IOSurface else { return nil }
        return Surface(value: surface)
    }

    var imageSize: CGSize? { (value as? NSImage)?.size }

    init?(_ shown: CALayer, model: CALayer) {
        guard var value = shown.contents as AnyObject? else { return nil }
        if shown !== model, CFGetTypeID(value) != CGImage.typeID, let own = model.contents as AnyObject? { value = own }
        self.value = value
        if CFGetTypeID(value) == CGImage.typeID {
            image = (value as! CGImage)
            isSurface = false
        } else {
            image = nil
            isSurface = value is IOSurface
        }
        rect = shown.contentsRect
        center = shown.contentsCenter
        gravity = LoomGravity(shown.contentsGravity)
        scale = shown.contentsScale
    }

    func render(in context: CGContext, size: CGSize) {
        let canvas = CALayer()
        canvas.bounds = CGRect(origin: .zero, size: size)
        canvas.contents = value
        canvas.render(in: context)
    }
}

extension CALayer {
    var mirrorSource: String {
        let name = String(describing: type(of: self))
        guard name == "CALayer" || name == "LoomLayer", let parent = superlayer else { return name }
        return name + "<" + String(describing: type(of: parent))
    }
}

extension GPUIMirrorResources {
    func picture(_ image: CGImage, in layer: CALayer) -> Shown? { picture(image, from: layer.mirrorSource) }
}

extension LoomMotionTrack {
    init(_ animation: CAAnimation?) {
        guard let animation = animation as? CAPropertyAnimation, let path = animation.keyPath, animation.valueFunction == nil else {
            self = .unknown
            return
        }
        self.init(path: path,
                  scales: { Self.values(animation, as: NSNumber.self)?.map { CGFloat($0.doubleValue) } },
                  points: { Self.values(animation, as: CGPoint.self) })
    }

    private static func values<T>(_ animation: CAPropertyAnimation, as type: T.Type) -> [T]? {
        guard !animation.isAdditive, !animation.isCumulative, staysBetween(animation.timingFunction) else { return nil }
        let values: [Any?]
        if let frames = animation as? CAKeyframeAnimation {
            guard frames.path == nil, frames.calculationMode == .linear || frames.calculationMode == .discrete,
                  let all = frames.values, !all.isEmpty, frames.timingFunctions?.allSatisfy(staysBetween) ?? true else { return nil }
            values = all
        } else if let basic = animation as? CABasicAnimation, !(basic is CASpringAnimation), basic.byValue == nil {
            values = [basic.fromValue, basic.toValue]
        } else {
            return nil
        }
        let typed = values.compactMap { $0 as? T }
        return typed.count == values.count ? typed : nil
    }

    private static func staysBetween(_ function: CAMediaTimingFunction?) -> Bool {
        guard let function else { return true }
        var first: [Float] = [0, 0], second: [Float] = [0, 0]
        function.getControlPoint(at: 1, values: &first)
        function.getControlPoint(at: 2, values: &second)
        return curveStaysBetweenItsEnds(first[1], second[1])
    }
}
#endif

final class LoomGroupMask: CALayer {
    override init() {
        super.init()
        backgroundColor = CGColor(gray: 0, alpha: 1)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func action(forKey event: String) -> CAAction? { NSNull() }
}

final class LoomGroupBand: CALayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

extension LoomRasterSpace {
    static func holdsDeepRaster(_ layer: CALayer, depth: Int = 0) -> Bool {
        if layer is ImageLayer, isDeep(layer.contents) { return true }
        guard depth < maxDeepRasterDepth else { return false }
        for s in layer.sublayers ?? [] where holdsDeepRaster(s, depth: depth + 1) { return true }
        return false
    }
}

final class LoomMaterialLayer: CALayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

extension LoomMaterialKey {
    init(material: Int, dark: Bool, inactive: Bool = false, behindWindow: Bool = false) {
        self.init(material: material, dark: dark, reduced: LoomMaterialTemplates.reduceTransparency(), inactive: inactive, behindWindow: behindWindow)
    }

    var blendingMode: NSVisualEffectView.BlendingMode { behindWindow ? .behindWindow : .withinWindow }
}

extension LoomMaterialTemplates {
    static let side: CGFloat = 64
    static let kept: Set<String> = ["gaussianBlur", "colorSaturate"]
    static var cache = LoomMaterialStore<Data>()
    static var fills = LoomMaterialStore<CGColor>()
    static var missing = LoomMaterialStore<Void>()
    static var reduceTransparency: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    static func material(_ name: String) -> NSVisualEffectView.Material? {
        raw(name).flatMap { NSVisualEffectView.Material(rawValue: $0) }
    }

    static func data(_ key: LoomMaterialKey) -> Data? {
        if let d = cache[key] { return d }
        guard !key.reduced, !missing.contains(key) else { return nil }
        guard let data = capture(key) else {
            missing.insert(key)
            return nil
        }
        cache[key] = data
        return data
    }

    private static func render<Result>(_ key: LoomMaterialKey, _ read: (NSVisualEffectView) -> Result?) -> Result? {
        guard let material = NSVisualEffectView.Material(rawValue: key.material) else { return nil }
        let rect = NSRect(x: 0, y: 0, width: side, height: side)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance.loom(dark: key.dark)
        let view = NSVisualEffectView(frame: rect)
        view.wantsLayer = true
        view.material = material
        view.blendingMode = key.blendingMode
        view.state = key.inactive ? .inactive : .active
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        defer { window.contentView = nil }
        return read(view)
    }

    static func fill(_ key: LoomMaterialKey) -> CGColor? {
        if let color = fills[key] { return color }
        let drawn: CGColor? = render(key) { view in
            guard let layer = view.layer else { return nil }
            let space = LoomRasterSpace.sRGB
            var pixel = [UInt8](repeating: 0, count: 4)
            guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.translateBy(x: -side / 2, y: -side / 2)
            layer.render(in: ctx)
            let alpha = CGFloat(pixel[3]) / 255
            guard alpha > 0 else { return nil }
            return CGColor(colorSpace: space, components: [CGFloat(pixel[0]) / 255 / alpha, CGFloat(pixel[1]) / 255 / alpha, CGFloat(pixel[2]) / 255 / alpha, 1])
        }
        if let drawn { fills[key] = drawn }
        return drawn
    }

    private static func capture(_ key: LoomMaterialKey) -> Data? {
        render(key) { view in
            if key.inactive {
                guard let group = view.layer?.sublayers?.first, let flat = group.sublayers?.filter({ type(of: $0) == CALayer.self }), !flat.isEmpty else { return nil }
                group.sublayers = flat
                return archive(group)
            }
            guard let backdrop = find(view.layer) else {
                guard key.keepsWholeView, let flat = view.layer?.sublayers?.first else { return nil }
                return archive(flat)
            }
            if key.keepsWholeView, let group = backdrop.superlayer { return archive(group) }
            backdrop.filters = (backdrop.filters as? [NSObject])?.filter { kept.contains(String(describing: $0)) }
            backdrop.backgroundColor = nil
            backdrop.isOpaque = false
            backdrop.autoresizingMask = []
            backdrop.sublayers = nil
            backdrop.mask = nil
            return try? NSKeyedArchiver.archivedData(withRootObject: backdrop, requiringSecureCoding: false)
        }
    }

    private static func archive(_ group: CALayer) -> Data? {
        group.removeFromSuperlayer()
        group.autoresizingMask = []
        for s in group.sublayers ?? [] { s.autoresizingMask = [] }
        return try? NSKeyedArchiver.archivedData(withRootObject: group, requiringSecureCoding: false)
    }

    private static func find(_ l: CALayer?) -> CALayer? {
        guard let l = l else { return nil }
        if NSStringFromClass(type(of: l)) == "CABackdropLayer" { return l }
        for s in l.sublayers ?? [] { if let f = find(s) { return f } }
        return nil
    }

    static func captured(_ key: LoomMaterialKey) -> Bool {
        key.reduced ? fills[key] != nil : cache[key] != nil
    }

    static func clone(_ key: LoomMaterialKey) -> CALayer? {
        for candidate in key.candidates {
            if let layer = cloneExact(candidate) { return layer }
        }
        return nil
    }

    private static func cloneExact(_ key: LoomMaterialKey) -> CALayer? {
        if key.reduced {
            guard let color = fill(key) else { return nil }
            let layer = LoomMaterialLayer()
            layer.backgroundColor = color
            layer.isOpaque = true
            return layer
        }
        guard let d = data(key) else { return nil }
        let u = try? NSKeyedUnarchiver(forReadingFrom: d)
        u?.requiresSecureCoding = false
        return u?.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? CALayer
    }
}

final class LoomMaterial {
    let root = LoomMaterialLayer()
    let tint = LoomMaterialLayer()
    private(set) var key: LoomMaterialKey?
    private(set) var backdrop: CALayer?
    var followsWindow = false
    var activeTint: CGColor?
    var inactiveTint: CGColor?
    private var shape = LoomMaterialShape()
    private var masks: (tint: LoomMaterialLayer, backdrop: LoomMaterialLayer)?
    private var host: LoomMaterialLayer?
    var scaledShapeMask = false

    init() {
        root.anchorPoint = .zero
        root.masksToBounds = true
        tint.anchorPoint = .zero
        root.addSublayer(tint)
    }

    private var full: Bool { key?.keepsWholeView ?? false }

    func configure(key: LoomMaterialKey, tint color: CGColor, inactiveTint flat: CGColor? = nil) {
        defer {
            let shown = key.shown(color, inactiveTint: flat, captured: LoomMaterialTemplates.captured(key))
            if tint.backgroundColor != shown { tint.backgroundColor = shown }
        }
        guard key != self.key else { return }
        self.key = key
        backdrop?.removeFromSuperlayer()
        backdrop = LoomMaterialTemplates.clone(key)
        if let b = backdrop {
            b.delegate = LoomActionlessDelegate.shared
            b.autoresizingMask = []
            b.anchorPoint = .zero
            b.frame = CGRect(origin: .zero, size: shape.size)
            for s in full ? b.sublayers ?? [] : [] {
                s.delegate = LoomActionlessDelegate.shared
                s.anchorPoint = .zero
                s.frame = b.frame
            }
            (host ?? root).insertSublayer(b, at: 0)
        }
    }

    func setInactive(_ inactive: Bool) {
        guard followsWindow, let key, key.inactive != inactive else { return }
        let base = activeTint ?? tint.backgroundColor ?? LoomTheme.rgb(0, 0)
        configure(key: key.with(inactive: inactive), tint: base, inactiveTint: inactiveTint)
    }

    func layout(size: CGSize, radius: CGFloat, curve: LoomCurve?) {
        let fit = shape.fit(size, radius: radius, animated: curve != nil)
        guard fit.changed else { return }
        let rect = CGRect(origin: .zero, size: size)
        for l in [root, tint, backdrop, host, masks?.tint, masks?.backdrop].compactMap({ $0 }) + (full ? backdrop?.sublayers ?? [] : []) {
            if fit.moves, let c = curve {
                l.add(c.animation(keyPath: "bounds", from: NSValue(rect: (l.presentation() ?? l).bounds)), forKey: "bounds")
            }
            l.frame = rect
        }
        if fit.moves, let c = curve, root.cornerRadius != shape.radius {
            root.add(c.animation(keyPath: "cornerRadius", from: (root.presentation() ?? root).cornerRadius), forKey: "cornerRadius")
        }
        root.cornerRadius = shape.radius
    }

    func mask(_ image: CGImage?) {
        guard let image else {
            if masks != nil {
                tint.mask = nil
                host?.mask = nil
                masks = nil
            }
            if let h = host {
                if let b = backdrop { root.insertSublayer(b, at: 0) }
                h.removeFromSuperlayer()
                host = nil
            }
            return
        }
        let pair = masks ?? (LoomMaterialLayer(), LoomMaterialLayer())
        masks = pair
        let h: LoomMaterialLayer
        if let existing = host {
            h = existing
        } else {
            h = LoomMaterialLayer()
            h.anchorPoint = .zero
            h.frame = CGRect(origin: .zero, size: shape.size)
            root.insertSublayer(h, below: tint)
            if let b = backdrop { h.addSublayer(b) }
            host = h
        }
        for m in [pair.tint, pair.backdrop] {
            if m.anchorPoint != .zero { m.anchorPoint = .zero }
            if m.bounds.size != shape.size { m.frame = CGRect(origin: .zero, size: shape.size) }
            if m.contentsGravity != .resizeAspect { m.contentsGravity = .resizeAspect }
            if (m.contents as AnyObject?) !== image { m.contents = image }
        }
        if tint.mask !== pair.tint { tint.mask = pair.tint }
        if h.mask !== pair.backdrop { h.mask = pair.backdrop }
    }

    func reset() {
        mask(nil)
        followsWindow = false
        activeTint = nil
        inactiveTint = nil
        scaledShapeMask = false
        if root.maskedCorners != LoomCornerRadii.all { root.maskedCorners = LoomCornerRadii.all }
        root.removeFromSuperlayer()
        root.removeAllAnimations()
        tint.removeAllAnimations()
        backdrop?.removeAllAnimations()
    }
}
