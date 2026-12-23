import Foundation
import LoomCore
import LoomGeometry

enum Stand {
    static var now = 0.0
    static var log: [String] = []
    static var reduced = false
    static var uncapturable: Set<Int> = []
    static func note(_ s: String) { log.append(s) }
}

func CACurrentMediaTime() -> Double { Stand.now }
typealias CFData = Data
typealias CFTimeInterval = Double

final class CGColorSpace: Hashable {
    let name: String
    init(_ name: String) { self.name = name }
    static let sRGB = CGColorSpace("sRGB")
    static func == (a: CGColorSpace, b: CGColorSpace) -> Bool { a.name == b.name }
    func hash(into h: inout Hasher) { h.combine(name) }
}
func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace("device") }
func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace("gray") }
enum CGColorRenderingIntent { case defaultIntent }

final class CGColor: Hashable, CustomStringConvertible {
    let space: CGColorSpace
    let components: [CGFloat]?
    init?(colorSpace: CGColorSpace, components: [CGFloat]) { space = colorSpace; self.components = components }
    var alpha: CGFloat { components?.last ?? 1 }
    func copy(alpha: CGFloat) -> CGColor? { CGColor(colorSpace: space, components: (components ?? []).dropLast() + [alpha]) }
    func converted(to s: CGColorSpace, intent: CGColorRenderingIntent, options: Any?) -> CGColor? { alpha == 0.123 ? nil : CGColor(colorSpace: s, components: components ?? []) }
    static func == (a: CGColor, b: CGColor) -> Bool { a.space == b.space && a.components == b.components }
    func hash(into h: inout Hasher) { h.combine(components) }
    var description: String { "\(space.name)\(components ?? [])" }
}

extension CGColor { convenience init(gray: CGFloat, alpha: CGFloat) { self.init(colorSpace: CGColorSpace("gray"), components: [gray, alpha])! } }
final class CGDataProvider {
    let data: Data?
    init?(data: CFData) { self.data = data }
}
struct CGBitmapInfo: OptionSet {
    let rawValue: UInt32
    static let byteOrder32Little = CGBitmapInfo(rawValue: 8192)
}
enum CGImageAlphaInfo: UInt32 { case none = 0, premultipliedLast = 1, premultipliedFirst = 2 }
enum CGBlendMode { case sourceOut }
final class CGImage: CustomStringConvertible {
    let tag: String
    var dataProvider: CGDataProvider?
    init(_ tag: String) { self.tag = tag }
    init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: Any?, shouldInterpolate: Bool, intent: CGColorRenderingIntent) {
        tag = "mask \(width)x\(height) \(provider.data?.count ?? -1)"
    }
    var description: String { tag }
}
final class CGPath: CustomStringConvertible {
    let tag: String
    init(roundedRect r: CGRect, cornerWidth w: CGFloat, cornerHeight h: CGFloat, transform: Any?) { tag = "rounded \(r) \(w) \(h)" }
    func applyWithBlock(_ f: (Int) -> Void) { for i in 0..<tag.count { f(i) } }
    var description: String { tag }
}
final class CGContext {
    let width, height, bytesPerRow: Int
    var ops: [String] = []
    init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {
        guard width > 0, height > 0 else { return nil }
        self.width = width; self.height = height; self.bytesPerRow = bytesPerRow == 0 ? width * 4 : bytesPerRow
        ops.append("context \(width) \(height) \(space.name) \(bitmapInfo)")
        if let data, width == 1 { data.storeBytes(of: 0xFF_30_20_10, as: UInt32.self) }
    }
    func op(_ s: String) { ops.append(s) }
    func scaleBy(x: CGFloat, y: CGFloat) { op("scale \(x) \(y)") }
    func translateBy(x: CGFloat, y: CGFloat) { op("translate \(x) \(y)") }
    func concatenate(_ t: CGAffineTransform) { op("concat \(t)") }
    func saveGState() { op("save") }
    func restoreGState() { op("restore") }
    func addPath(_ p: CGPath) { op("path \(p)") }
    func clip() { op("clip") }
    func clip(to r: CGRect) { op("clip \(r)") }
    func clip(to r: CGRect, mask: CGImage) { op("clip \(r) \(mask)") }
    func setAlpha(_ a: CGFloat) { op("alpha \(a)") }
    func setBlendMode(_ m: CGBlendMode) { op("blend \(m)") }
    func setShadow(offset: CGSize, blur: CGFloat, color: CGColor?) { op("shadow \(offset) \(blur) \(String(describing: color))") }
    func beginTransparencyLayer(auxiliaryInfo: Any?) { op("begin") }
    func endTransparencyLayer() { op("end") }
    func draw(_ i: CGImage, in r: CGRect) { op("draw \(i) \(r)") }
    func setFillColor(_ c: CGColor) { op("fill \(c)") }
    func fillEllipse(in r: CGRect) { op("ellipse \(r)") }
    func makeImage() -> CGImage? {
        let image = CGImage(ops.joined(separator: ";"))
        image.dataProvider = CGDataProvider(data: Data(repeating: 7, count: bytesPerRow * height))
        return image
    }
}
extension CGAffineTransform: CustomStringConvertible { public var description: String { "\(a) \(b) \(c) \(d) \(tx) \(ty)" } }

struct CATransform3D { var t: LoomTransform3D }
extension CATransform3D {
    init(_ t: LoomTransform3D) { self.t = t }
    init?(loom v: Value) { return nil }
    var m34: CGFloat { get { t.m34 } set { t.m34 = newValue } }
}
extension LoomTransform3D { init(_ t: CATransform3D) { self = t.t } }
let CATransform3DIdentity = CATransform3D(t: .identity)
func CATransform3DTranslate(_ t: CATransform3D, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { CATransform3D(t: LoomTransform3D.identity.translatedBy(x: x, y: y, z: z).concatenating(t.t)) }
func CATransform3DRotate(_ t: CATransform3D, _ a: CGFloat, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { CATransform3D(t: LoomTransform3D(rotationAngle: a, x: x, y: y, z: z).concatenating(t.t)) }
func CATransform3DScale(_ t: CATransform3D, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { CATransform3D(t: LoomTransform3D.identity.scaledBy(x: x, y: y, z: z).concatenating(t.t)) }
func CATransform3DEqualToTransform(_ a: CATransform3D, _ b: CATransform3D) -> Bool { a.t == b.t }
func CATransform3DIsAffine(_ t: CATransform3D) -> Bool { t.t.m34 == 0 }
func CATransform3DGetAffineTransform(_ t: CATransform3D) -> CGAffineTransform { CGAffineTransform(a: t.t.m11, b: t.t.m12, c: t.t.m21, d: t.t.m22, tx: t.t.m41, ty: t.t.m42) }

protocol CAAction {}
extension NSNull: CAAction {}
protocol CALayerDelegate: AnyObject {}
struct Name<Tag>: Equatable, RawRepresentable { var rawValue: String; init(rawValue: String) { self.rawValue = rawValue } }
enum FilterTag {}; enum GravityTag {}; enum ShapeTag {}; enum ModeTag {}; enum RenderTag {}; enum CapTag {}; enum JoinTag {}
typealias CALayerContentsFilter = Name<FilterTag>
typealias CALayerContentsGravity = Name<GravityTag>
typealias CAEmitterLayerEmitterShape = Name<ShapeTag>
typealias CAEmitterLayerEmitterMode = Name<ModeTag>
typealias CAEmitterLayerRenderMode = Name<RenderTag>
typealias CAShapeLayerLineCap = Name<CapTag>
typealias CAShapeLayerLineJoin = Name<JoinTag>
extension Name where Tag == FilterTag { static let nearest = Name(rawValue: "nearest"), linear = Name(rawValue: "linear"), trilinear = Name(rawValue: "trilinear") }
extension Name where Tag == GravityTag { static let resize = Name(rawValue: "resize"), resizeAspect = Name(rawValue: "resizeAspect") }
extension Name where Tag == CapTag { static let butt = Name(rawValue: "butt"), round = Name(rawValue: "round"), square = Name(rawValue: "square") }
extension Name where Tag == JoinTag { static let miter = Name(rawValue: "miter"), round = Name(rawValue: "round"), bevel = Name(rawValue: "bevel") }
struct CACornerMask: OptionSet { let rawValue: UInt }
enum LoomCornerRadii { static let all = CACornerMask(rawValue: 15) }

final class CAMediaTimingFunction { enum Kind { case easeInEaseOut, easeOut }; let name: Kind; init(name: Kind) { self.name = name } }
class CAAnimation { var isRemovedOnCompletion = true; var note: String { "animation" } }
final class CABasicAnimation: CAAnimation {
    let keyPath: String
    var fromValue: Any?, toValue: Any?
    var duration = 0.0
    var timingFunction: CAMediaTimingFunction?
    init(keyPath: String) { self.keyPath = keyPath }
    override var note: String { "\(keyPath) \(String(describing: fromValue)) \(String(describing: toValue)) \(duration) \(String(describing: timingFunction?.name))" }
}
extension NSValue {
    convenience init(caTransform3D t: CATransform3D) { self.init(rect: CGRect(x: t.t.m11, y: t.t.m13, width: t.t.m41, height: t.t.m43)) }
}
extension LoomCurve {
    func animation(keyPath: String, from: Any?, to: Any? = nil) -> CAAnimation {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = from; a.toValue = to; a.duration = duration
        return a
    }
}
enum CATransaction {
    static func begin() { Stand.note("begin") }
    static func commit() { Stand.note("commit") }
    static func setDisableActions(_ b: Bool) { Stand.note("disable \(b)") }
}
enum LoomLayerTransaction {
    static func still(_ f: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); f(); CATransaction.commit() }
}

class CAFilterStand: NSObject {
    let name: String
    init(_ name: String) { self.name = name }
    override var description: String { name }
}
final class CIFilter: NSObject {
    let text: String
    init?(name: String) { text = name }
    init?(name: String, parameters: [String: Any]) { text = name + parameters.keys.sorted().map { " \($0)=\(parameters[$0]!)" }.joined() }
    override var description: String { text }
}
let kCIInputRadiusKey = "inputRadius", kCIInputSaturationKey = "inputSaturation", kCIInputBrightnessKey = "inputBrightness"
func NSSelectorFromString(_ s: String) -> String { s }
func NSStringFromClass(_ c: AnyClass) -> String { String(describing: c) }

class CALayer: NSObject {
    static func instancesRespond(to: String) -> Bool { true }
    var keyed: [String: Any] = [:]
    override init() { super.init() }
    init(layer: Any) { super.init() }
    func action(forKey event: String) -> CAAction? { nil }
    weak var delegate: CALayerDelegate?
    weak var superlayer: CALayer?
    var sublayers: [CALayer]? {
        didSet { for l in oldValue ?? [] where !(sublayers ?? []).contains(where: { $0 === l }) && l.superlayer === self { l.superlayer = nil }; for l in sublayers ?? [] { l.superlayer = self } }
    }
    var mask: CALayer?
    var bounds = CGRect.zero, position = CGPoint.zero, anchorPoint = CGPoint(x: 0.5, y: 0.5)
    var frame: CGRect {
        get { CGRect(x: position.x - anchorPoint.x * bounds.width, y: position.y - anchorPoint.y * bounds.height, width: bounds.width, height: bounds.height) }
        set { bounds.size = newValue.size; position = CGPoint(x: newValue.minX + anchorPoint.x * newValue.width, y: newValue.minY + anchorPoint.y * newValue.height) }
    }
    var transform = CATransform3DIdentity, sublayerTransform = CATransform3DIdentity
    var contents: Any?
    var contentsScale: CGFloat = 1, contentsGravity = CALayerContentsGravity.resize
    var minificationFilter = CALayerContentsFilter.linear, magnificationFilter = CALayerContentsFilter.linear
    var cornerRadius: CGFloat = 0, maskedCorners = LoomCornerRadii.all
    var masksToBounds = false, isHidden = false, isOpaque = false, isDoubleSided = true, isGeometryFlipped = false, shouldRasterize = false
    var opacity: Float = 1, shadowOpacity: Float = 0
    var shadowRadius: CGFloat = 3, shadowOffset = CGSize.zero, shadowColor: CGColor?, shadowPath: CGPath?
    var zPosition: CGFloat = 0
    var speed: Float = 1, timeOffset = 0.0, beginTime = 0.0
    var backgroundColor: CGColor?
    var filters: [Any]?, backgroundFilters: [Any]?, compositingFilter: Any?
    var autoresizingMask: [Int] = [1]
    var cornerCurve = "circular"
    private(set) var animations: [String: CAAnimation] = [:]
    func contentsAreFlipped() -> Bool { isGeometryFlipped }
    func presentation() -> Self? { nil }
    func convert(_ r: CGRect, to l: CALayer) -> CGRect { r }
    func addSublayer(_ l: CALayer) { l.removeFromSuperlayer(); sublayers = (sublayers ?? []) + [l] }
    func insertSublayer(_ l: CALayer, at i: UInt32) { l.removeFromSuperlayer(); var s = sublayers ?? []; s.insert(l, at: Int(i)); sublayers = s }
    func insertSublayer(_ l: CALayer, below b: CALayer) { l.removeFromSuperlayer(); var s = sublayers ?? []; s.insert(l, at: s.firstIndex { $0 === b } ?? 0); sublayers = s }
    func removeFromSuperlayer() { let p = superlayer; p?.sublayers = p?.sublayers?.filter { $0 !== self }; superlayer = nil }
    func add(_ a: CAAnimation, forKey k: String) { animations[k] = a }
    func removeAnimation(forKey k: String) { animations[k] = nil }
    func removeAllAnimations() { animations = [:] }
    func render(in c: CGContext) { c.op("render \(type(of: self)) \(opacity)") }
    func loomCopyCornerCurve(from other: CALayer) { cornerCurve = other.cornerCurve }
    var facts: String { "" }
    func dump(_ depth: Int = 0) -> String {
        var s = String(repeating: " ", count: depth) + "\(type(of: self)) \(bounds) \(position) \(anchorPoint) \(transform.t) \(sublayerTransform.t) \(contents.map { "\($0)" } ?? "-") \(contentsScale) \(contentsGravity.rawValue) \(minificationFilter.rawValue) \(magnificationFilter.rawValue) \(cornerRadius) \(maskedCorners.rawValue) \(masksToBounds) \(isHidden) \(isOpaque) \(isDoubleSided) \(opacity) \(speed) \(timeOffset) \(beginTime) \(backgroundColor.map { "\($0)" } ?? "-") \(filters.map { "\($0)" } ?? "-") \(backgroundFilters.map { "\($0)" } ?? "-") \(compositingFilter.map { "\($0)" } ?? "-") \(autoresizingMask) \(cornerCurve) \(delegate == nil) \(keyed.keys.sorted().map { "\($0)=\(keyed[$0]!)" }) \(facts)\n"
        for k in animations.keys.sorted() { s += String(repeating: " ", count: depth) + "* \(k): \(animations[k]!.note)\n" }
        if let mask { s += "mask " + mask.dump(depth + 1) }
        for l in sublayers ?? [] { s += l.dump(depth + 1) }
        return s
    }
    func copyTree() -> CALayer {
        let c = CABackdropLayer.make(like: self)
        c.bounds = bounds; c.position = position; c.anchorPoint = anchorPoint; c.backgroundColor = backgroundColor; c.isOpaque = isOpaque
        c.filters = filters; c.autoresizingMask = autoresizingMask
        c.sublayers = sublayers?.map { $0.copyTree() }
        return c
    }
}
final class CABackdropLayer: CALayer {
    static func make(like l: CALayer) -> CALayer { l is CABackdropLayer ? CABackdropLayer() : CALayer() }
}
extension NSObject {
    func setValue(_ v: Any?, forKey k: String) { if let l = self as? CALayer { l.keyed[k] = v } else if let b = self as? Behavior { b.keyed[k] = v } }
    func value(forKey k: String) -> Any? { (self as? CALayer)?.keyed[k] ?? (self as? Behavior)?.keyed[k] }
}
final class Behavior: NSObject { var keyed: [String: Any] = [:]; override var description: String { keyed.keys.sorted().map { "\($0)=\(keyed[$0]!)" }.joined(separator: ",") } }
class CAReplicatorLayer: CALayer {
    var instanceCount = 1, instanceTransform = CATransform3DIdentity, instanceDelay = 0.0, instanceAlphaOffset: Float = 0
    override var facts: String { "\(instanceCount) \(instanceTransform.t) \(instanceDelay) \(instanceAlphaOffset)" }
}
class CATransformLayer: CALayer {}
class CAShapeLayer: CALayer {}
final class CAEmitterCell: NSObject {
    var birthRate: Float = 0, lifetime: Float = 0, lifetimeRange: Float = 0
    var velocity: CGFloat = 0, velocityRange: CGFloat = 0, emissionLongitude: CGFloat = 0, emissionRange: CGFloat = 0, spin: CGFloat = 0, spinRange: CGFloat = 0
    var scale: CGFloat = 1, scaleRange: CGFloat = 0, scaleSpeed: CGFloat = 0, xAcceleration: CGFloat = 0, yAcceleration: CGFloat = 0
    var alphaSpeed: Float = 0, alphaRange: Float = 0, redRange: Float = 0, greenRange: Float = 0, blueRange: Float = 0, redSpeed: Float = 0, greenSpeed: Float = 0, blueSpeed: Float = 0
    var color: CGColor?, contents: Any?, contentsScale: CGFloat = 1
    override var description: String { "cell \(birthRate) \(lifetime) \(lifetimeRange) \(velocity) \(velocityRange) \(emissionLongitude) \(emissionRange) \(spin) \(spinRange) \(scale) \(scaleRange) \(scaleSpeed) \(xAcceleration) \(yAcceleration) \(alphaSpeed) \(alphaRange) \(redRange) \(greenRange) \(blueRange) \(redSpeed) \(greenSpeed) \(blueSpeed) \(color.map { "\($0)" } ?? "-") \(contents.map { "\($0)" } ?? "-") \(contentsScale)" }
}
class CAEmitterLayer: CALayer {
    var emitterPosition = CGPoint.zero, emitterSize = CGSize.zero, emitterShape = CAEmitterLayerEmitterShape(rawValue: "point")
    var emitterMode = CAEmitterLayerEmitterMode(rawValue: "volume"), renderMode = CAEmitterLayerRenderMode(rawValue: "unordered")
    var emitterCells: [CAEmitterCell]?, birthRate: Float = 1
    override var facts: String { "\(emitterPosition) \(emitterSize) \(emitterShape.rawValue) \(emitterMode.rawValue) \(renderMode.rawValue) \(birthRate) \(emitterCells ?? [])" }
}

class NSView: NSObject {}
final class NSAppearance { let dark: Bool; init(_ dark: Bool) { self.dark = dark }; static func loom(dark: Bool) -> NSAppearance? { NSAppearance(dark) } }
final class NSWindow {
    struct Style: OptionSet { let rawValue: Int; static let borderless = Style([]) }
    enum Backing { case buffered }
    init(contentRect: CGRect, styleMask: Style, backing: Backing, defer: Bool) { Stand.note("window \(contentRect)") }
    var isReleasedWhenClosed = true
    var appearance: NSAppearance?
    var contentView: NSView? { didSet { if contentView == nil { Stand.note("content gone") }; (contentView as? NSVisualEffectView)?.window = self } }
    var isKeyWindow = false, isMainWindow = false, canBecomeKey = true
}
final class NSVisualEffectView: NSView {
    struct Material: RawRepresentable, Equatable {
        let rawValue: Int
        init?(rawValue: Int) { self.rawValue = rawValue }
        private init(_ r: Int) { rawValue = r }
        static let titlebar = Material(3), selection = Material(4), menu = Material(5), popover = Material(6), hudWindow = Material(13)
    }
    enum BlendingMode { case behindWindow, withinWindow }
    enum State { case active, inactive }
    init(frame: CGRect) { super.init() }
    var wantsLayer = false
    var material = Material.titlebar, blendingMode = BlendingMode.withinWindow, state = State.active
    weak var window: NSWindow?
    var layer: CALayer?
    func layoutSubtreeIfNeeded() {}
    func displayIfNeeded() {
        Stand.note("display \(material.rawValue) \(blendingMode) \(state) \(window?.appearance?.dark ?? false) \(wantsLayer)")
        let code = material.rawValue * 4 + (state == .inactive ? 1 : 0) + (blendingMode == .behindWindow ? 2 : 0)
        guard !Stand.uncapturable.contains(code) else { return }
        let root = CALayer(), group = CALayer(), flat = CALayer(), other = CALayer()
        flat.backgroundColor = LoomTheme.rgb(UInt32(code), 0.5)
        if state == .active, material.rawValue != 6 {
            let backdrop = CABackdropLayer()
            backdrop.filters = [CAFilterStand("gaussianBlur"), CAFilterStand("noise"), CAFilterStand("colorSaturate")]
            backdrop.sublayers = [other]
            group.sublayers = [backdrop, flat]
        } else {
            group.sublayers = [flat, CATransformLayer(), other]
        }
        root.sublayers = [group]
        layer = root
    }
}
final class NSWorkspace { static let shared = NSWorkspace(); var accessibilityDisplayShouldReduceTransparency: Bool { Stand.reduced } }
final class NSApplication { static let shared = NSApplication(); var isActive = false }
enum LoomApplicationActivity { static var isActive: Bool { NSApplication.shared.isActive } }

enum Archive { static var kept: [CALayer] = [] }
let NSKeyedArchiveRootObjectKey = "root"
enum NSKeyedArchiver {
    static func archivedData(withRootObject o: CALayer, requiringSecureCoding: Bool) throws -> Data {
        Archive.kept.append(o.copyTree())
        Stand.note("archive " + o.dump())
        return Data("\(Archive.kept.count - 1)".utf8)
    }
}
final class NSKeyedUnarchiver {
    let index: Int
    var requiresSecureCoding = true
    init(forReadingFrom d: Data) throws { index = Int(String(decoding: d, as: UTF8.self)) ?? 0 }
    func decodeObject(forKey: String) -> Any? { Archive.kept[index].copyTree() }
}
final class NSHashTable<T: AnyObject> {
    private var items: [T] = []
    static func weakObjects() -> NSHashTable<T> { NSHashTable<T>() }
    func add(_ t: T) { if !items.contains(where: { $0 === t }) { items.append(t) } }
    func remove(_ t: T) { items.removeAll { $0 === t } }
    var count: Int { items.count }
    var allObjects: [T] { items }
}

enum LoomRasterSpace { static let sRGB = CGColorSpace.sRGB }
final class LoomBitmap {
    let context: CGContext
    init?(width: Int, height: Int, space: CGColorSpace) { guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: 0) else { return nil }; context = c }
    func makeImage() -> CGImage? { context.makeImage() }
}
final class LoomTheme {
    var isDark = false
    var images: ((String) -> CGImage?)? = { $0.hasPrefix("t") ? CGImage("theme " + $0) : nil }
    static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: .sRGB, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha])!
    }
    func color(_ r: ColorRef?, default d: String) -> CGColor {
        let s = r.map { "\($0)" } ?? d
        var h: UInt32 = isDark ? 99 : 5
        for b in s.utf8 { h = h &* 31 &+ UInt32(b) }
        if h % 11 == 0 { return CGColor(colorSpace: CGColorSpace("gray"), components: [0.5, 1])! }
        return LoomTheme.rgb(h & 0xFFFFFF, [0, 0.5, 1, 1, 0.123][Int(h >> 8) % 5])
    }
}
enum ImageLayer { static func render(_ n: String, size: CGSize, color: CGColor, scale: CGFloat, weight: String?) -> CGImage? { CGImage("render \(n) \(size) \(color) \(scale)") } }
final class LoomActionlessDelegate: NSObject, CALayerDelegate { static let shared = LoomActionlessDelegate() }
final class LoomPathLayer: CAShapeLayer {}
final class LoomTextKitParagraph { func draw(in c: CGContext, at p: CGPoint) { c.op("paragraph \(p)") } }
final class TextBox { var nativeParagraph: LoomTextKitParagraph?; var hostContentFilter: Int?; var hostDecoration: Int?; var spoilers: [Int] = [], emojis: [Int] = [] }
final class TextLayer: CALayer {
    var box: TextBox?, selection: Int?, inset: CGFloat = 0, align = 0
    static func origin(_ b: TextBox, bounds: CGRect, inset: CGFloat, align: Int) -> CGPoint { CGPoint(x: 1, y: 2) }
    func showingOneImage(_ f: () -> Void) -> Bool { false }
}
struct Hosted { var layer: CALayer }
class LoomLayer: CALayer {
    var surface: LoomSurface?
    var hosted: Hosted?
    var keyframes: LoomKeyframes?
    var owner: Element?
    var curve: LoomCurve?
    var animating = false
    var modelAnchorPoint: CGPoint { anchorPoint }
    var modelHasBackgroundFilters: Bool { backgroundFilters != nil }
    var modelHasCompositingFilter: Bool { compositingFilter != nil }
    var modelHasSublayerTransform: Bool { sublayerTransform.t != .identity }
    var modelMaskedCorners: CACornerMask { maskedCorners }
    var modelCornerRadius: CGFloat { cornerRadius }
    var modelOpacity: Float { opacity }
}
enum SpoilerDust {
    static var behaves = true
    static func freeze(_ e: CAEmitterLayer, _ on: Bool) { e.speed = on ? 0 : 1 }
    static func behavior(_ n: String) -> NSObject? { behaves ? Behavior() : nil }
}
final class LoomMediaDustLayer: LoomEmitterLayer {
    enum Mode: Equatable { case moving, stationary }
    let mode: Mode
    var windowFrozen = false
    var state = ""
    init(mode: Mode) { self.mode = mode; super.init() }
    func layout(in b: CGRect, particles: Float?) { state += "layout \(b) \(String(describing: particles));" }
    func setRevealed(_ on: Bool, animated: Bool) { state += "revealed \(on) \(animated);" }
    func cut(_ r: [(CGRect, CGFloat)]) { state += "cut \(r);" }
    override var facts: String { "\(mode) \(windowFrozen) \(state)" }
}
protocol LoomLayerHost { var hasPendingUpdate: Bool { get }; func updateNow(); var size: CGSize { get }; var scale: CGFloat { get }; var layer: CALayer { get } }
final class LoomView: NSView {
    static func renderLayerWithoutMask(_ l: CALayer, in c: CGContext) { l.render(in: c) }
    var userActions: UInt64 = 0
    var window: NSWindow?
    let renderer = Renderer()
}
final class LoomGlass {}; final class LoomHostedGlassSlot {}; final class LoomMetalGlass {}; final class LoomMetalGlassGroup {}; final class LoomHostedGlassGroupSlot {}
final class LoomPointerBinding {}; final class LoomAlphaMorphology {}
final class LoomVariableBlur { let layer = CALayer() }
extension Renderer {
    func applyMorphology(_ l: LoomLayer, _ s: ElementStyle) {}
    func bindPointer(_ l: LoomLayer, _ e: Element) {}
    func unbindPointer(_ l: LoomLayer) {}
    func applyGlass(_ l: LoomLayer, _ e: Element) {}
    func applyVariableBlur(_ l: LoomLayer, _ e: Element) {}
    func recycleGlass(_ g: LoomGlass) {}
    func recycleHostedGlass(_ g: LoomHostedGlassSlot) {}
    func recycleMetalGlass(_ g: LoomMetalGlass, from: LoomLayer) {}
    func recycleMetalGlassGroup(_ g: LoomMetalGlassGroup, from: LoomLayer) {}
    func recycleGlassGroup(_ g: LoomHostedGlassGroupSlot) {}
    static func maskImage(_ m: Value, _ t: LoomTheme) -> CGImage? {
        guard case let .record(r) = m, let n = r["image"]?.text else { return nil }
        return t.images?(n)
    }
}
struct CGVector { var dx: CGFloat, dy: CGFloat }
