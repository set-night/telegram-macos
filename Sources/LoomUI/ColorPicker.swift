import LoomCore
import LoomGeometry

@_exported import struct LoomCore.LoomHSV

extension LoomHSV {
    public var cgColor: CGColor {
        let c = rgb
        return CGColor.loomSRGB(red: c.red, green: c.green, blue: c.blue, alpha: 1)
    }
}

final class ColorPickerLayer: LoomLayer {
    private var geometry: ColorPickerGeometry { ColorPickerGeometry(size: bounds.size) }

    private var state = ColorPickerState(picksWithoutPlane: true) {
        didSet {
            let redraw = ColorPickerRedraw.needed(from: oldValue.hsv, to: state.hsv)
            guard !redraw.isEmpty else { return }
            dirty.formUnion(redraw)
            setNeedsLayout()
        }
    }
    var hsv: LoomHSV { state.hsv }

    private struct DrawKey: Equatable {
        var size: CGSize
        var scale: CGFloat
        var space: CGColorSpace
    }

    private let plane = LoomColorPickerPart.make()
    private let bar = LoomColorPickerPart.make()
    private let knob = LoomColorPickerPart.make()
    private let pointer = LoomColorPickerPart.make()
    private(set) lazy var parts = [plane, bar, knob, pointer]
    private var dirty = ColorPickerRedraw.all
    private var drawn: DrawKey?

    override init() {
        super.init()
        for l in parts { addSublayer(l) }
        pointer.contentsGravity = .center
        pointer.edgeAntialiasingMask = []
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { fatalError() }

    override var contentsScale: CGFloat {
        didSet { if contentsScale != oldValue { setNeedsLayout() } }
    }

    override var rasterSpace: CGColorSpace {
        didSet { if rasterSpace !== oldValue { setNeedsLayout() } }
    }

    func reset() { state = ColorPickerState(picksWithoutPlane: true) }

    override func configure(_ e: Element, theme: LoomTheme) {
        state.apply(e.style.markers.asString)
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        flush()
    }

    func flush() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let key = DrawKey(size: bounds.size, scale: max(1, contentsScale), space: rasterSpace)
        LoomLayerTransaction.still {
            updateDrawing(key)
        }
    }

    private func updateDrawing(_ key: DrawKey) {
        if key != drawn {
            drawn = key
            dirty = .all
            plane.frame = geometry.planeFrame
            bar.frame = geometry.barFrame
            for l in parts where l.contentsScale != key.scale { l.contentsScale = key.scale }
            pointer.contents = ColorPickerLayer.pointerImage(scale: key.scale, space: ColorPickerLayer.deviceSpace)
        }
        let background = LoomColorPickerPalette.background(hsv.brightness)
        if backgroundColor != background { backgroundColor = background }
        if dirty.contains(.plane) { drawPlane(key) }
        if dirty.contains(.bar) { drawBar(key) }
        if dirty.contains(.knob) { drawKnob(key) }
        dirty = []
        placeKnobs(key.scale)
    }

    private func placeKnobs(_ scale: CGFloat) {
        let knobFrame = ColorPickerKnobPlacement(geometry.knobFrame(hsv), scale: scale).frame
        if knob.frame != knobFrame { knob.frame = knobFrame }
        let pointerFrame = geometry.pointerFrame(hsv.brightness)
        if pointer.frame != pointerFrame { pointer.frame = pointerFrame }
    }

    private func drawPlane(_ key: DrawKey) {
        guard let gradient = ColorPickerLayer.gradient(plane.bounds.size, scale: key.scale, space: key.space) else { plane.contents = nil; return }
        plane.contents = gradient.dimmed(1 - hsv.brightness, space: key.space)
    }

    private func drawBar(_ key: DrawKey) {
        let frame = geometry.barFrame
        guard frame.width > 0, frame.height > 0 else { bar.contents = nil; return }
        let hsv = self.hsv
        bar.contents = ColorPickerLayer.render(frame.size, scale: key.scale, space: key.space) { ctx, size in
            let bounds = CGRect(origin: .zero, size: size)
            let path = CGMutablePath()
            path.addRoundedRect(in: bounds, cornerWidth: bounds.height / 2, cornerHeight: bounds.height / 2)
            ctx.addPath(path)
            ctx.setFillColor(LoomColorPickerPalette.white)
            ctx.fillPath()
            let inner = CGMutablePath()
            let rect = bounds.insetBy(dx: 1, dy: 1)
            inner.addRoundedRect(in: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2)
            ctx.addPath(inner)
            ctx.clip()
            let color = LoomHSV(hue: hsv.hue, saturation: hsv.saturation, brightness: 1).cgColor
            var locations: [CGFloat] = [0, 1]
            if let gradient = CGGradient(colorsSpace: ColorPickerLayer.deviceSpace, colors: [color, LoomColorPickerPalette.black] as CFArray, locations: &locations) {
                ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: bounds.width, y: 0), options: [])
            }
        }
    }

    private func drawKnob(_ key: DrawKey) {
        let shadow = ColorPickerLayer.shadowImage(scale: key.scale, space: ColorPickerLayer.deviceSpace)
        let color = hsv.cgColor
        let frame = geometry.knobFrame(hsv), placement = ColorPickerKnobPlacement(frame, scale: key.scale)
        knob.contents = ColorPickerLayer.render(placement.frame.size, scale: key.scale, space: key.space) { ctx, _ in
            ctx.translateBy(x: placement.phase.x, y: placement.phase.y)
            let bounds = CGRect(origin: .zero, size: frame.size)
            ctx.setBlendMode(.copy)
            ctx.setFillColor(LoomColorPickerPalette.clear)
            ctx.fill(bounds)
            if let shadow { ctx.draw(shadow, in: bounds) }
            ctx.setBlendMode(.normal)
            ctx.setFillColor(LoomColorPickerPalette.white)
            ctx.fillEllipse(in: bounds.insetBy(dx: 3, dy: 3))
            ctx.setFillColor(color)
            ctx.fillEllipse(in: bounds.insetBy(dx: 4, dy: 4))
        }
    }

    func press(at location: CGPoint) -> String? { state.press(at: location, in: bounds.size) }

    func cancelTracking() { state.cancel() }

    func drag(to location: CGPoint) -> String? { state.drag(to: location, in: bounds.size) }

    func release() -> String? { state.release() }

    static let deviceSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    static func render(_ size: CGSize, scale: CGFloat, space: CGColorSpace, _ draw: (CGContext, CGSize) -> Void) -> CGImage? {
        guard let (w, h) = LoomRasterExtent.pixels(size, scale: scale), let ctx = LoomRasterSpace.context(width: w, height: h, space: space) else { return nil }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        draw(ctx, size)
        return ctx.makeImage()
    }

    static func drawGradient(_ ctx: CGContext, _ size: CGSize) {
        let colors = [0xff0000, 0xffff00, 0x00ff00, 0x00ffff, 0x0000ff, 0xff00ff, 0xff0000].map { rgb($0, 1) }
        var locations: [CGFloat] = [0.0, 0.16667, 0.33333, 0.5, 0.66667, 0.83334, 1.0]
        if let gradient = CGGradient(colorsSpace: deviceSpace, colors: colors as CFArray, locations: &locations) {
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: 0), options: [])
        }
        var overlayLocations: [CGFloat] = [0, 1]
        if let overlay = CGGradient(colorsSpace: deviceSpace, colors: [rgb(0xffffff, 0), rgb(0xffffff, 1)] as CFArray, locations: &overlayLocations) {
            ctx.drawLinearGradient(overlay, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    static func rgb(_ v: UInt32, _ alpha: CGFloat) -> CGColor {
        LoomColorPickerPalette.rgb(v, alpha: alpha)
    }

    private struct GradientKey: Hashable {
        var width: CGFloat
        var height: CGFloat
        var scale: CGFloat
        var space: ObjectIdentifier
    }

    private static var gradients: [(GradientKey, PlaneBitmap)] = []

    static func gradient(_ size: CGSize, scale: CGFloat, space: CGColorSpace) -> PlaneBitmap? {
        let key = GradientKey(width: size.width, height: size.height, scale: scale, space: ObjectIdentifier(space))
        if let hit = gradients.first(where: { $0.0 == key }) { return hit.1 }
        guard let bitmap = PlaneBitmap(size, scale: scale, space: space) else { return nil }
        if gradients.count >= 4 { gradients.removeFirst() }
        gradients.append((key, bitmap))
        return bitmap
    }

    private static var shadows: [CGFloat: CGImage] = [:]
    private static var pointers: [CGFloat: CGImage] = [:]

    static func shadowImage(scale: CGFloat, space: CGColorSpace) -> CGImage? {
        if let hit = shadows[scale] { return hit }
        let image = render(CGSize(width: ColorPickerGeometry.knobSide, height: ColorPickerGeometry.knobSide), scale: scale, space: space) { ctx, size in
            ctx.setBlendMode(.clear)
            ctx.setFillColor(LoomColorPickerPalette.clear)
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.setBlendMode(.normal)
            ctx.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 4.5, color: rgb(0x000000, 0.5))
            ctx.setFillColor(rgb(0x000000, 0.5))
            ctx.fillEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4))
        }
        shadows[scale] = image
        return image
    }

    static func pointerImage(scale: CGFloat, space: CGColorSpace) -> CGImage? {
        if let hit = pointers[scale] { return hit }
        let image = render(ColorPickerGeometry.pointerSize, scale: scale, space: space) { ctx, size in
            ctx.setBlendMode(.clear)
            ctx.setFillColor(LoomColorPickerPalette.clear)
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.setBlendMode(.normal)
            ctx.setFillColor(LoomColorPickerPalette.black)
            ctx.setStrokeColor(LoomColorPickerPalette.white)
            ctx.setLineWidth(1)
            ctx.setLineCap(.round)
            for mark in ColorPickerGeometry.pointerMarks {
                ctx.addLines(between: mark)
                ctx.closePath()
                ctx.drawPath(using: .fillStroke)
            }
        }
        pointers[scale] = image
        return image
    }
}

final class PlaneBitmap {
    let width: Int
    let height: Int
    let image: CGImage

    init?(_ size: CGSize, scale: CGFloat, space: CGColorSpace) {
        guard let (w, h) = LoomRasterExtent.pixels(size, scale: scale), let ctx = LoomRasterSpace.context(width: w, height: h, space: space) else { return nil }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        ColorPickerLayer.drawGradient(ctx, size)
        guard let image = ctx.makeImage() else { return nil }
        width = w
        height = h
        self.image = image
    }

    func dimmed(_ alpha: CGFloat, space: CGColorSpace) -> CGImage? {
        let k = LoomColorPickerDimming.factor(Double(alpha))
        if k == 255 { return image }
        guard let data = image.dataProvider?.data as Data? else { return nil }
        var pixels = [UInt8](data)
        LoomColorPickerDimming.apply(to: &pixels, width: width, height: height, bytesPerRow: image.bytesPerRow, factor: k)
        return LoomBitmap.image(pixels, width: width, height: height, bytesPerRow: image.bytesPerRow, space: space)
    }
}
