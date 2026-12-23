import AppKit
import LoomCore

public enum LoomHostedKeyframes {
    public static let tracks: [String] = LoomHostedKeyframePlan.tracks
    public static let strokeMaskName = "loom.hostedStrokeMask"

    private static func objects(_ samples: LoomHostedKeyframePlan.Samples, color: ((Double) -> CGColor)?) -> [Any] {
        switch samples {
        case let .numbers(numbers): return numbers.map { NSNumber(value: $0) }
        case let .points(points): return points.map { NSValue(point: $0) }
        case let .sizes(sizes): return sizes.map { NSValue(rect: CGRect(origin: .zero, size: $0)) }
        case let .transforms(transforms): return transforms.map { NSValue(caTransform3D: CATransform3D($0)) }
        case let .colors(progress): return color.map { progress.map($0) } ?? []
        case let .stops(stops): return stops.map(locations)
        }
    }

    private static func locations(_ stops: [Double]) -> [NSNumber] { stops.map { NSNumber(value: $0) } }

    private static func strokeMask(_ stroke: LoomHostedKeyframePlan.Stroke, on layer: CALayer) -> CAShapeLayer? {
        guard layer.mask == nil || layer.mask?.name == strokeMaskName, layer.bounds.width > 0,
              let path = LoomPathData.path(stroke.path) else { return nil }
        let scale = stroke.scale(width: layer.bounds.width)
        let scaled = CGMutablePath()
        scaled.addPath(path, transform: CGAffineTransform(scaleX: scale, y: scale))
        let shape = CAShapeLayer()
        shape.name = strokeMaskName
        shape.frame = layer.bounds
        shape.path = scaled
        shape.fillColor = nil
        shape.strokeColor = CGColor(gray: 0, alpha: 1)
        shape.lineWidth = CGFloat(stroke.lineWidth) * scale
        shape.lineCap = .round
        shape.lineJoin = .round
        return shape
    }

    @discardableResult
    public static func run(_ value: Value, on layer: CALayer, key: String, timing: CAMediaTimingFunction? = nil, color: ((Double) -> CGColor)? = nil, completion: (() -> Void)? = nil) -> Bool {
        let gradient = layer as? CAGradientLayer
        let surface: LoomHostedSurface = gradient.map { LoomHostedSurface.gradient(stops: $0.colors?.count) } ?? (layer is CAShapeLayer ? .shape : .plain)
        guard let plan = LoomHostedKeyframePlan(value, on: surface, colored: color != nil) else { return false }
        if let gradient {
            if case let .points(points)? = plan.samples(of: "endPoint"), let point = points.last { gradient.endPoint = point }
            if case let .stops(stops)? = plan.samples(of: "gradientStops"), let last = stops.last { gradient.locations = locations(last) }
        }
        var mask: CAShapeLayer?
        if plan.samples(of: "strokeEnd") != nil {
            guard let shape = plan.stroke.flatMap({ strokeMask($0, on: layer) }) else { return false }
            mask = shape
        }
        let timeline = timing ?? plan.timeline.map(LoomCurve.timingFunction)
        let curves = LoomKeyframeTiming(plan.frames)
        let now = CACurrentMediaTime()
        let isolated = mask != nil || timeline != nil
        if isolated {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let timeline { CATransaction.setAnimationTimingFunction(timeline) }
        }
        defer { if isolated { CATransaction.commit() } }
        for (index, channel) in plan.channels.enumerated() {
            let host: CALayer = channel.track == "strokeEnd" ? (mask ?? layer) : layer
            let values = objects(channel.samples, color: color)
            let animation = CAKeyframeAnimation(keyPath: channel.keyPath)
            animation.values = values
            if let times = plan.times(for: values.count) { animation.keyTimes = locations(times) }
            animation.calculationMode = .linear
            animation.timingFunction = timeline
            if timeline == nil { animation.timingFunctions = curves.functions(for: channel.track, values: values.count) }
            animation.isAdditive = channel.additive
            animation.duration = plan.frames.duration
            if plan.startsLater { animation.beginTime = host.convertTime(plan.frames.since ?? now, from: nil) + plan.frames.delay }
            switch plan.fill {
            case .removed: break
            case .backwards: animation.fillMode = .backwards
            case .forwards: animation.fillMode = .forwards
            case .both: animation.fillMode = .both
            }
            if plan.keeps { animation.isRemovedOnCompletion = false }
            if index == plan.channels.count - 1, let completion { animation.delegate = LoomAnimationCompletion { _ in completion() } }
            host.add(animation, forKey: plan.name(of: channel, key: key))
        }
        if let mask {
            layer.mask = mask
            guard let lifetime = plan.strokeMaskLifetime else { return true }
            DispatchQueue.main.asyncAfter(deadline: .now() + lifetime) { [weak layer, weak mask] in
                guard let layer, let mask, layer.mask === mask else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.mask = nil
                CATransaction.commit()
            }
        }
        return true
    }
}

public extension LoomHostedKeyframes {
    static func clip(_ layer: CALayer, size: CGSize, style: LoomRecord) {
        guard let value = style["corners"], let corners = LoomCornerRadii(value, fallback: 0) else { return }
        let mask = layer.mask as? LoomPathMask ?? LoomPathMask()
        let box = CGRect(origin: .zero, size: size)
        let path = corners.path(box)
        let (duration, curve) = LoomCurve.parse(style["animation"] ?? .null)
        if path == mask.path && duration > 0 { return }
        let from = mask.presentation()?.path ?? mask.path
        mask.removeAnimation(forKey: "path")
        mask.path = path
        if layer.mask !== mask { layer.mask = mask }
        if let from, from != path, duration > 0, let curve {
            mask.add(curve.animation(keyPath: "path", from: from, to: path), forKey: "path")
        }
    }

    static func transition(_ spec: LoomRecord, on layer: CALayer, key: String) {
        guard let fade = LoomHostedFade(spec) else { return }
        let transition = CATransition()
        transition.type = .fade
        transition.duration = fade.duration
        transition.timingFunction = fade.timing.map(LoomCurve.timingFunction)
        layer.add(transition, forKey: key)
    }

    static func sequence(_ spec: LoomRecord, frames: [CGImage], on layer: CALayer, key: String) {
        layer.removeAnimation(forKey: key)
        guard let pictures = LoomHostedPictures(spec, count: frames.count) else { layer.contents = nil; return }
        layer.contents = frames[pictures.shown]
        guard let playback = pictures.playback else { return }
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames
        animation.calculationMode = .discrete
        animation.duration = playback.duration
        if playback.repeats {
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
        }
        if let since = playback.since {
            animation.beginTime = layer.convertTime(since, from: nil)
        }
        if let offset = playback.offset { animation.timeOffset = offset }
        layer.add(animation, forKey: key)
    }
}
