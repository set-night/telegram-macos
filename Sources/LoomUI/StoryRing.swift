import LoomCore
import LoomCoreAnimation
import LoomCoreAnimationCA
import LoomGeometry

typealias LoomStoryRingModel = LoomStoryRing<CGColor>

private let ringColors = LoomStoryRingColors<CGColor> { LoomTheme.rgb($0) }

extension LoomStoryRing where Color == CGColor {
    static var basicColors: [CGColor] { ringColors.basic }
    static var closeColors: [CGColor] { ringColors.close }
    static var liveColors: [CGColor] { ringColors.live }
    static var seenLight: [CGColor] { ringColors.seenLight }

    init() {
        self.init(.null, defaults: ringColors, seen: nil) { _ in nil }
    }

    init(_ value: Value, theme: LoomTheme) {
        self.init(value, defaults: ringColors, seen: Self.defaultSeen(theme)) { theme.colorOrNil($0) }
    }

    var progressColors: [CGColor] { progressColors(ringColors) }

    static func defaultSeen(_ theme: LoomTheme) -> [CGColor] {
        guard theme.isDark else { return seenLight }
        let gray = theme.color(.token("secondary"), default: "secondary")
        let c = gray.copy(alpha: 0.5) ?? gray
        return [c, c]
    }

    static func gradient(_ colors: [CGColor]) -> CGGradient? {
        guard !colors.isEmpty else { return nil }
        let space = CGColorSpaceCreateDeviceRGB()
        if colors.count == 2 {
            var locations: [CGFloat] = [0, 1]
            return CGGradient(colorsSpace: space, colors: colors as CFArray, locations: &locations)
        }
        return CGGradient(colorsSpace: space, colors: (colors.count == 1 ? [colors[0], colors[0]] : colors) as CFArray, locations: nil)
    }

    func segments(size: CGSize) -> (seen: CGPath, unseen: CGPath)? {
        guard let layout = self.arcs(diameter: size.width) else { return nil }
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let radius = layout.radius
        func arcs(_ range: Range<Int>) -> CGPath {
            let path = CGMutablePath()
            for i in range {
                let start = layout.start(i)
                path.move(to: CGPoint(x: center.x + cos(start) * radius, y: center.y + sin(start) * radius))
                path.addArc(center: center, radius: radius, startAngle: start, endAngle: start + layout.angle, clockwise: false)
            }
            return path
        }
        return (arcs(layout.seen), arcs(layout.unseen))
    }

    func outline(size: CGSize) -> CGPath {
        let lineWidth = ringWidth
        let diameter = size.width
        let rect = CGRect(origin: CGPoint(x: size.width * 0.5 - diameter * 0.5, y: size.height * 0.5 - diameter * 0.5), size: size).insetBy(dx: lineWidth * 0.5, dy: lineWidth * 0.5)
        if rounded {
            let corner = self.corner(width: size.width, height: size.height)
            return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        }
        return CGPath(ellipseIn: rect, transform: nil)
    }

    func draw(in ctx: CGContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let lineWidth = ringWidth
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        let start = CGPoint(x: 0, y: 0), end = CGPoint(x: 0, y: size.height)
        if let parts = segments(size: size) {
            let passes: [(CGPath, [CGColor])] = [
                (parts.seen, seen),
                (parts.unseen, activeColors),
            ] + (unseen > 0 ? [(parts.seen, activeColors.map { $0.copy(alpha: 1 - spacing) ?? $0 })] : [])
            for (path, colors) in passes where !path.isEmpty {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.replacePathWithStrokedPath()
                ctx.clip()
                if let g = LoomStoryRingModel.gradient(colors) {
                    ctx.drawLinearGradient(g, start: start, end: end, options: [])
                }
                ctx.restoreGState()
            }
            return
        }
        ctx.saveGState()
        ctx.addPath(outline(size: size))
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        if let g = LoomStoryRingModel.gradient(live || active ? activeColors : seen) {
            ctx.drawLinearGradient(g, start: start, end: end, options: [])
        }
        ctx.restoreGState()
    }
}

struct LoomStoryRingImage: Hashable {
    static let cache = LoomImageCache<LoomStoryRingImage>(byteLimit: 2 << 20, countLimit: 128)

    let model: LoomStoryRingModel
    let size: CGSize
    let scale: CGFloat
    let space: CGColorSpace

    func image() -> CGImage? {
        if let hit = Self.cache.get(self) { return hit }
        let drawn = draw()
        Self.cache.set(self, drawn)
        return drawn
    }

    private func draw() -> CGImage? {
        guard let (width, height) = LoomRuntimeLimits.bitmap(width: size.width, height: size.height, scale: scale, rounding: .toNearestOrAwayFromZero),
              let context = LoomRasterSpace.context(width: width, height: height, space: space) else { return nil }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        model.draw(in: context, size: size)
        return context.makeImage()
    }
}

final class StoryRingLayer: LoomLayer {
    static let fadeKey = "storyRingOpacity"
    let ringLayer = LoomActionlessDelegate.layer()
    private var colorLayer: LoomHostLayer?
    #if (DEBUG || LOOM_BENCH) && os(macOS)
    weak var gpuiView: LoomView?
    #endif

    override var rasterSpace: CGColorSpace {
        didSet {
            if rasterSpace !== oldValue, let model { showRing(model.drawing) }
        }
    }

    private(set) var model: LoomStoryRingModel?
    private var shown: LoomStoryRingImage?
    private(set) var draws = 0

    override func commonInit() {
        super.commonInit()
        masksToBounds = false
        ringLayer.anchorPoint = .zero
        addSublayer(ringLayer)
    }

    var showsProgress: Bool { colorLayer != nil }

    func reset() {
        model = nil
        shown = nil
        ringLayer.contents = nil
        ringLayer.opacity = 1
        ringLayer.removeAllAnimations()
        colorLayer?.removeFromSuperlayer()
        colorLayer = nil
    }

    override func configure(_ e: Element, theme: LoomTheme) {
        apply(LoomStoryRingModel(e.style.storyRing, theme: theme))
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        if let model, ringLayer.frame.size != bounds.size {
            layoutRing(model, previous: model, animated: false)
        }
    }

    func apply(_ next: LoomStoryRingModel) {
        let animated = model != nil
        let previous = model
        model = next
        layoutRing(next, previous: previous, animated: animated && next.movesUpload(from: previous) && !LoomView.input.reducesMotion)
        if previous?.showsProgress != next.showsProgress {
            fade(next.showsProgress, animated: animated)
        }
    }

    private func layoutRing(_ m: LoomStoryRingModel, previous: LoomStoryRingModel?, animated: Bool) {
        showRing(m.drawing)
        guard m.showsProgress else { return }
        let frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.width)
        let inset = m.lineWidth * 0.5
        let stroke = LoomEllipseStroke(rect: frame.insetBy(dx: inset, dy: inset), width: m.progressWidth)
        let loading = m.upload == nil
        let mask = LoomStrokeLayer(bounds: frame, stroke: stroke, end: m.progressValue.map(Double.init) ?? LoomStoryRingMotion.dashLength, replicas: loading ? LoomStoryRingMotion.copies : nil)
        #if (DEBUG || LOOM_BENCH) && os(macOS)
        if LoomGPUIOverlay.enabled {
            let overlay = colorLayer as? LoomGPUIOverlay ?? LoomGPUIOverlay()
            if colorLayer == nil {
                overlay.opacity = 0
                colorLayer = overlay
                addSublayer(overlay)
            }
            overlay.apply(mask, paint: .init(start: .zero, end: .init(x: 0, y: 1), colors: m.progressColors),
                          scale: contentsScale, rotation: loading ? LoomStoryRingMotion.sweep : LoomStoryRingMotion.spin,
                          trim: loading ? LoomStoryRingMotion.trim : nil, animated: animated, view: gpuiView)
            return
        }
        #endif
        let current = colorLayer as? LoomCAGradient
        let replaced = current == nil ? colorLayer?.appKitLayer : nil
        defer { replaced?.removeFromSuperlayer() }
        let colorLayer: LoomCAGradient
        if let current {
            colorLayer = current
            if previous?.progressColors != m.progressColors {
                colorLayer.colors = m.progressColors
            }
        } else {
            colorLayer = LoomCAGradient()
            colorLayer.anchorPoint = .zero
            colorLayer.opacity = replaced?.opacity ?? 0
            colorLayer.apply(.init(start: .zero, end: .init(x: 0, y: 1), colors: m.progressColors))
            self.colorLayer = colorLayer
            addSublayer(colorLayer)
        }
        let transaction = LoomFrameCommit.transaction
        colorLayer.apply(mask, in: transaction, transition: animated ? 0.3 : nil)
        colorLayer.animateMask(loading ? LoomStoryRingMotion.sweep : LoomStoryRingMotion.spin, trim: loading ? LoomStoryRingMotion.trim : nil, in: transaction)
    }

    private func showRing(_ drawing: LoomStoryRingModel) {
        if ringLayer.frame != bounds { ringLayer.frame = bounds }
        let next = LoomStoryRingImage(model: drawing, size: bounds.size, scale: contentsScale, space: rasterSpace)
        guard shown != next else { return }
        shown = next
        ringLayer.contentsScale = contentsScale
        ringLayer.contents = next.image()
        draws += 1
    }

    private func fade(_ shows: Bool, animated: Bool) {
        let ringTarget: Float = shows ? 0 : 1
        animateOpacity(ringLayer, to: ringTarget, animated: animated)
        if shows {
            if let colorLayer { animateOpacity(colorLayer, to: 1, animated: animated) }
        } else if let colorLayer {
            self.colorLayer = nil
            if animated {
                animateOpacity(colorLayer, to: 0, animated: true, removing: true)
            } else {
                colorLayer.removeFromSuperlayer()
            }
        }
    }

    private func animateOpacity(_ host: LoomHostLayer, to value: Float, animated: Bool, removing: Bool = false) {
        guard let layer = host.appKitLayer else { return }
        let from = layer.presentation()?.opacity ?? layer.opacity
        layer.opacity = value
        guard animated, from != value else {
            if removing { layer.removeFromSuperlayer() }
            return
        }
        let transaction = LoomFrameCommit.transaction
        let track = LoomScalarTrack(.opacity, .tween(Double(from), Double(value)), duration: 0.2, curve: .easeOut)
        let remove: () -> Void = { [weak layer] in layer?.removeFromSuperlayer() }
        guard removing, LoomFrameCommit.defers else {
            return transaction.animate(track, on: layer, key: Self.fadeKey, completion: removing ? remove : nil)
        }
        transaction.animate(track, on: layer, key: Self.fadeKey)
        if !LoomFrameCommit.afterAnimations(on: layer, keys: [Self.fadeKey], remove) { remove() }
    }
}

#if (DEBUG || LOOM_BENCH) && os(macOS)
final class GPUIRingDrawing: GPUIDrawing {
    let side: CGFloat
    let ring: GPUIRing
    private let scale: CGFloat
    private(set) lazy var picture: CGImage? = draw()

    init(_ ring: GPUIRing, side: CGFloat, scale: CGFloat) {
        self.ring = ring
        self.side = side
        self.scale = scale
    }

    func natural(contentsScale: CGFloat) -> CGSize { CGSize(width: side, height: side) }

    private func draw() -> CGImage? {
        let colors = [ring.top, ring.bottom].map(GPUIColor.unpacked) as CFArray
        guard let gradient = CGGradient(colorsSpace: LoomRasterSpace.sRGB, colors: colors, locations: nil) else { return nil }
        return LoomRaster.image(in: ring.rect, scale: scale, space: LoomRasterSpace.sRGB) { context in
            let center = CGPoint(x: ring.rect.midX, y: ring.rect.midY), radius = CGFloat(ring.radius)
            for arc in ring.arcs where arc.length > 0 {
                let start = CGFloat(arc.start)
                context.move(to: CGPoint(x: center.x + radius * cos(start), y: center.y + radius * sin(start)))
                context.addArc(center: center, radius: radius, startAngle: start, endAngle: start + CGFloat(arc.length), clockwise: false)
            }
            guard !context.isPathEmpty else { return }
            context.setLineWidth(CGFloat(ring.width))
            context.setLineCap(.round)
            context.replacePathWithStrokedPath()
            context.clip()
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: side), options: [])
        }
    }
}
#endif
