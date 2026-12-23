import Foundation
import LoomCore
import LoomCoreAnimation
import QuartzCore

public enum LoomPlainLayer {
    public static func make() -> CALayer { CALayer() }
}

public enum LoomColorPickerPart {
    private static let noActions: [String: CAAction] = ["position": NSNull(), "bounds": NSNull(), "frame": NSNull(), "contents": NSNull(), "contentsScale": NSNull(), "opacity": NSNull(), "backgroundColor": NSNull(), "sublayers": NSNull(), "hidden": NSNull(), "onOrderIn": NSNull(), "onOrderOut": NSNull()]

    public static func make() -> CALayer {
        let layer = CALayer()
        layer.actions = noActions
        layer.anchorPoint = .zero
        return layer
    }
}

open class LoomActionlessLayer: CALayer {
    public override func action(forKey event: String) -> CAAction? { NSNull() }
}

private final class StoryRingImageLayer: LoomActionlessLayer {
    override init() {
        super.init()
        anchorPoint = .zero
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }
}

public final class LoomStoryRingLayers {
    public let ring: CALayer = StoryRingImageLayer()
    public var progress: CALayer?

    public init() {}

    public func reset() {
        ring.contents = nil
        ring.opacity = 1
        ring.removeAllAnimations()
        progress?.removeFromSuperlayer()
        progress = nil
    }
}

public final class LoomWallpaperPart: CALayer {
    public override func action(forKey event: String) -> CAAction? { NSNull() }
}

public final class LoomWallpaperLinear: CAGradientLayer {
    public var key: [CGFloat] = []

    public override func action(forKey event: String) -> CAAction? { NSNull() }
}

public final class LoomWallpaperLayer: CALayer {
    public var colors: [[Float]] = []
    public var phase: Int?
    public var pixelSize: CGSize = .zero
    public let pattern = LoomWallpaperPattern()

    public override init() {
        super.init()
        contentsGravity = .resize
    }

    public override init(layer: Any) {
        super.init(layer: layer)
    }

    public required init?(coder: NSCoder) { fatalError() }

    public override func action(forKey event: String) -> CAAction? { NSNull() }

    public var linear: LoomWallpaperLinear? {
        sublayers?.first(where: { $0 is LoomWallpaperLinear }) as? LoomWallpaperLinear
    }

    public var tiles: [LoomWallpaperPart] {
        (sublayers ?? []).compactMap { $0 as? LoomWallpaperPart }
    }

    public func animateContents(_ images: [CGImage], duration: Double) {
        guard let last = images.last else { return }
        contents = last
        let a = CAKeyframeAnimation(keyPath: "contents")
        a.values = images
        a.duration = duration
        a.calculationMode = .linear
        a.isRemovedOnCompletion = true
        removeAnimation(forKey: "contents")
        add(a, forKey: "contents")
    }
}

public enum LoomPlaneLayer {
    public static func make() -> CALayer {
        let layer = CALayer()
        layer.actions = ["bounds": NSNull(), "position": NSNull(), "sublayers": NSNull()]
        return layer
    }
}

public enum LoomBlur {
    public static let keyPath = LoomBlurFilter.keyPath
    public static let animationKey = "loom.blur"
    public static let keyframeKey = "loom.kf.blur"

    public static func filter(_ radius: CGFloat) -> NSObject { LoomBlurFilter.make(radius) }

    public static func radius(_ layer: CALayer) -> CGFloat {
        guard layer.filters?.isEmpty == false, let n = layer.value(forKeyPath: keyPath) as? NSNumber else { return 0 }
        return CGFloat(n.doubleValue)
    }

    public static func shownRadius(_ layer: CALayer) -> CGFloat {
        guard layer.animation(forKey: animationKey) != nil || layer.animation(forKey: keyframeKey) != nil, let p = layer.presentation() else { return radius(layer) }
        return radius(p)
    }

    public static func basic(from: CGFloat, to: CGFloat, duration: Double, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = NSNumber(value: Double(from))
        a.toValue = NSNumber(value: Double(to))
        a.duration = duration
        a.timingFunction = timing
        return a
    }
}

public final class LoomVariableBlur {
    public static let layerName = "loom.variableBlur"
    public static let maskSourceName = "mask_source"
    public static let backdropClass: CALayer.Type? = NSClassFromString("CABackdropLayer") as? CALayer.Type

    public static func filter(_ name: String) -> NSObject? {
        guard let cls = NSClassFromString("CAFilter"), let object = cls as AnyObject as? NSObjectProtocol else { return nil }
        for selector in [Selector(("filterWithType:")), NSSelectorFromString("filterWithName:")] where object.responds(to: selector) {
            if let result = object.perform(selector, with: name)?.takeUnretainedValue() as? NSObject {
                return result
            }
        }
        return nil
    }

    public let layer: CALayer
    public let radius: CGFloat
    public let maskSource: CALayer?
    private var maskKey: (any Equatable)?
    private var mask: CGImage?

    public init?(radius: CGFloat, delegate: CALayerDelegate) {
        guard let cls = LoomVariableBlur.backdropClass else { return nil }
        layer = cls.init()
        layer.name = LoomVariableBlur.layerName
        layer.anchorPoint = .zero
        layer.delegate = delegate
        self.radius = radius
        if #available(macOS 26.0, *) {
            let source = CALayer()
            source.name = LoomVariableBlur.maskSourceName
            source.anchorPoint = .zero
            source.delegate = delegate
            layer.addSublayer(source)
            maskSource = source
        } else {
            maskSource = nil
        }
        applyFilter()
    }

    private func applyFilter() {
        guard let blur = LoomVariableBlur.filter("variableBlur") else { return }
        blur.setValue(radius, forKey: "inputRadius")
        blur.setValue(true, forKey: "inputNormalizeEdges")
        if maskSource != nil {
            blur.setValue(LoomVariableBlur.maskSourceName, forKey: "inputSourceSublayerName")
        } else {
            guard let mask else { return }
            blur.setValue(mask, forKey: "inputMaskImage")
        }
        LoomLayerTransaction.still {
            layer.filters = [blur]
        }
    }

    public func updateMask<Key: Equatable>(_ key: Key, makeImage: () -> CGImage?) {
        guard key != (maskKey as? Key) else { return }
        maskKey = key
        mask = makeImage()
        if let maskSource {
            maskSource.contents = mask
        } else {
            applyFilter()
        }
    }
}

private final class Stroke: CAShapeLayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

private final class Replicas: CAReplicatorLayer {
    override func action(forKey event: String) -> CAAction? { NSNull() }
}

public final class LoomCAGradient: CAGradientLayer {
    private var model: LoomStrokeLayer?
    private lazy var stroke = Stroke()

    public override func action(forKey event: String) -> CAAction? { NSNull() }

    public func apply(_ paint: LoomLinearGradient<[CGColor]>) {
        startPoint = paint.start.cgPoint
        endPoint = paint.end.cgPoint
        colors = paint.colors
    }

    public func apply(_ next: LoomStrokeLayer, in transaction: LoomAnimationTransaction, transition: Double? = nil) {
        let previous = model
        guard previous != next else { return }
        model = next
        if previous == nil {
            stroke.fillColor = nil
            stroke.strokeColor = CGColor(gray: 1, alpha: 1)
            stroke.lineCap = .round
            stroke.lineJoin = .round
        }
        if previous == nil || previous?.replicas != next.replicas {
            if previous != nil {
                stroke.removeAllAnimations()
                stroke.removeFromSuperlayer()
                mask = nil
            }
            if let copies = next.replicas {
                let group = Replicas()
                group.instanceCount = copies.count
                group.instanceDelay = copies.delay
                group.instanceTransform = CATransform3DMakeRotation(copies.step, 0, 0, 1)
                group.transform = CATransform3DMakeRotation(copies.rotation, 0, 0, 1)
                group.addSublayer(stroke)
                mask = group
            } else {
                mask = stroke
            }
        }
        if previous?.bounds != next.bounds { frame = next.bounds.cgRect }
        if previous?.bounds != next.bounds || previous?.replicas != next.replicas {
            stroke.frame = next.bounds.cgRect
            if let group = mask as? Replicas {
                group.bounds = next.bounds.cgRect
                group.position = CGPoint(x: next.bounds.midX, y: next.bounds.midY)
            }
        }
        if previous?.stroke.rect != next.stroke.rect {
            stroke.path = CGPath(ellipseIn: next.stroke.rect.cgRect, transform: nil)
        }
        if previous?.stroke.width != next.stroke.width { stroke.lineWidth = next.stroke.width }
        if previous?.end != next.end {
            if let previous, previous.replicas == next.replicas {
                if let transition, transition > 0 {
                    let from = Double(stroke.presentation()?.strokeEnd ?? CGFloat(previous.end))
                    let track = LoomScalarTrack(.strokeEnd, .tween(from, next.end), duration: transition, curve: .easeInOut)
                    transaction.animate(track, on: stroke, key: "strokeEnd")
                } else {
                    stroke.removeAnimation(forKey: "strokeEnd")
                }
            }
            stroke.strokeEnd = next.end
        }
    }

    public func animateMask(_ rotation: LoomScalarTrack, trim: LoomScalarTrack?, in transaction: LoomAnimationTransaction) {
        guard let mask else { return }
        if mask.animation(forKey: "rotation") == nil {
            transaction.animate(rotation, on: mask, key: "rotation")
        }
        if let trim, stroke.animation(forKey: "dash") == nil {
            transaction.animate(trim, on: stroke, key: "dash")
        }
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
    public static let hideDuration = LoomTextDust.hideDuration
    public static let revealDuration = LoomTextDust.revealDuration

    public static let speckle: CGImage? = {
        let alpha: [UInt8] = [73, 230, 230, 73, 230, 255, 255, 230, 230, 255, 255, 231, 74, 231, 228, 74]
        let gray: [UInt8] = [255, 254, 254, 255, 254, 255, 255, 254, 254, 255, 255, 254, 255, 254, 255, 255]
        let data = zip(gray, alpha).flatMap { [$0, $1] }
        guard let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2), let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: 8, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()

    public static func behavior(_ type: String) -> NSObject? {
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

    public static func install(_ emitter: LoomDustEmitter, on layer: CAEmitterLayer, color: CGColor? = nil) {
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
        let word = LoomTextDust.word(CGRect(origin: .zero, size: rect.size))
        let area = word.map { Float($0.width * $0.height) } ?? 0
        update(layer, rect: rect, color: color, wordRects: [word ?? .zero], birthRate: LoomDustEmitter.births(area: area, density: LoomTextDust.density))
    }

    public static func update(_ layer: CAEmitterLayer, rect: CGRect, color: CGColor, wordRects: [CGRect], birthRate: Float) {
        if layer.frame != rect { layer.frame = rect }
        layer.setValue(wordRects.map(NSValue.init(rect:)), forKey: "emitterRects")
        if layer.value(forKey: "emitterBehaviors") != nil { pull(layer, over: rect.size) }
        layer.emitterCells?.first?.color = color
        self.birthRate(birthRate, on: layer)
    }

    public static func birthRate(_ rate: Float, on layer: CAEmitterLayer) {
        guard let cell = layer.emitterCells?.first else { return }
        cell.birthRate = rate
        layer.emitterCells = [cell]
    }

    public static func pull(_ layer: CAEmitterLayer, over size: CGSize) {
        let pull = LoomDustEmitter.pull(size)
        layer.setValue(pull.radius, forKeyPath: "emitterBehaviors.fingerAttractor.radius")
        layer.setValue(pull.falloff, forKeyPath: "emitterBehaviors.fingerAttractor.falloff")
    }

    public static func wander(_ layer: CAEmitterLayer, along path: LoomDustWander, through points: [CGPoint]) {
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
        guard frozen != (layer.speed == 0) else { return }
        if frozen {
            let paused = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = paused
        } else {
            let paused = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - paused
        }
    }

    public static func fade(_ layer: CALayer, from: Float, to: Float, duration: Double, curve: CAMediaTimingFunctionName) {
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

extension LoomAnimationTransaction {
    public func commit(_ changes: () -> Void) {
        CATransaction.begin()
        changes()
        CATransaction.commit()
    }

    public func animate(_ track: LoomScalarTrack, on layer: CALayer, key: String, completion: (() -> Void)? = nil) {
        guard track.isValid else {
            completion?()
            return
        }
        let path: String
        switch track.property {
        case .rotation: path = "transform.rotation.z"
        case .opacity: path = "opacity"
        case .strokeStart: path = "strokeStart"
        case .strokeEnd: path = "strokeEnd"
        }
        let animation: CAPropertyAnimation
        switch track.values {
        case let .tween(from, to):
            let basic = CABasicAnimation(keyPath: path)
            basic.fromValue = from
            basic.toValue = to
            animation = basic
        case let .keyframes(keys):
            let frames = CAKeyframeAnimation(keyPath: path)
            frames.keyTimes = keys.map { NSNumber(value: $0.at) }
            frames.values = keys.map { $0.value }
            animation = frames
        }
        let timing: CAMediaTimingFunctionName
        switch track.curve {
        case .linear: timing = .linear
        case .easeOut: timing = .easeOut
        case .easeInOut: timing = .easeInEaseOut
        }
        animation.timingFunction = CAMediaTimingFunction(name: timing)
        animation.duration = track.duration
        if track.repeats { animation.repeatCount = .infinity }
        if let targetTime {
            animation.beginTime = layer.convertTime(targetTime, from: nil)
            animation.fillMode = .backwards
        }
        if let completion {
            commit {
                CATransaction.setCompletionBlock(completion)
                layer.add(animation, forKey: key)
            }
        } else {
            layer.add(animation, forKey: key)
        }
    }
}

public struct LoomSnapshotLayer {
    public let frame: CGRect
    private let layer: CALayer

    public init(_ layer: CALayer, frame: CGRect, presented: Bool = false) {
        self.frame = frame
        self.layer = presented ? layer.presentation() ?? layer : layer
    }

    public func draw(in ctx: CGContext, height: Int, union: CGRect, scale: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.translateBy(x: frame.minX - union.minX, y: frame.minY - union.minY)
        ctx.scaleBy(x: frame.width / max(1, layer.bounds.width), y: frame.height / max(1, layer.bounds.height))
        ctx.translateBy(x: -layer.bounds.minX, y: -layer.bounds.minY)
        layer.render(in: ctx)
        ctx.restoreGState()
    }
}

public final class LoomCaptureHintPill {
    public static var visibleDuration: TimeInterval = 2.5
    public let layer = CALayer()
    private let label = CALayer()
    private var hideWork: DispatchWorkItem?
    private var rendered: (text: String, scale: CGFloat, color: CGColor)?

    public init() {
        layer.zPosition = 10_000
        layer.masksToBounds = true
        layer.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull()]
        label.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull()]
        layer.addSublayer(label)
    }

    public var isShown: Bool { layer.superlayer != nil }

    public func show(_ text: String, ink: CGColor, frame: CGRect, label place: CGRect, in host: CALayer, placedIn reference: CALayer, scale: CGFloat, fill: CGColor, draw: (CGContext) -> Void) {
        render(text, size: place.size, scale: scale, ink: ink, draw: draw)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = fill
        layer.cornerRadius = frame.height / 2
        layer.frame = host.convert(frame, from: reference)
        label.frame = place
        if layer.superlayer !== host { host.addSublayer(layer) }
        CATransaction.commit()
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? 0
        fade.toValue = 1
        fade.duration = 0.15
        layer.opacity = 1
        layer.add(fade, forKey: "fade")
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LoomCaptureHintPill.visibleDuration, execute: work)
    }

    public func hide() {
        hideWork?.cancel()
        hideWork = nil
        layer.removeAnimation(forKey: "fade")
        layer.removeFromSuperlayer()
    }

    private func fadeOut() {
        hideWork = nil
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.hideWork == nil, self.layer.opacity == 0 else { return }
            self.layer.removeFromSuperlayer()
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.3
        layer.opacity = 0
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    private func render(_ text: String, size: CGSize, scale: CGFloat, ink: CGColor, draw: (CGContext) -> Void) {
        if let rendered, rendered.text == text, rendered.scale == scale, rendered.color == ink { return }
        let pixelWidth = max(1, Int(size.width * scale))
        let pixelHeight = max(1, Int(size.height * scale))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.scaleBy(x: scale, y: scale)
        draw(context)
        label.contents = context.makeImage()
        label.contentsScale = scale
        rendered = (text, scale, ink)
    }
}
