#if DEBUG && os(macOS)
import AppKit
import LoomCore
import XCTest
@testable import LoomUI

private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class MirrorShapesParityTests: XCTestCase {
    private var random = Seeded(state: 1)
    private var views: [NSView] = []
    private func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &random) < p }
    private func number(_ range: ClosedRange<Double>) -> Double { (Double.random(in: range, using: &random) * 8).rounded() / 8 }
    private func pick<T>(_ values: [T]) -> T { values[Int.random(in: 0..<values.count, using: &random)] }
    private func color() -> CGColor {
        let alpha = pick([0, 0.4, 1, 1, 1] as [CGFloat])
        if chance(0.1) { return CGColor(gray: CGFloat(number(0...1)), alpha: alpha) }
        return CGColor(srgbRed: CGFloat(number(0...1)), green: CGFloat(number(0...1)), blue: CGFloat(number(0...1)), alpha: alpha)
    }
    private func box() -> CGRect { CGRect(x: number(-20...60), y: number(-20...60), width: number(4...90), height: number(4...90)) }

    private func path() -> CGPath {
        let rect = box()
        switch Int.random(in: 0..<6, using: &random) {
        case 0: return CGPath(rect: rect, transform: nil)
        case 1, 2:
            let radius = min(rect.width, rect.height) / pick([2, 3, 8])
            return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case 3: return CGPath(roundedRect: rect, cornerWidth: rect.width / 4, cornerHeight: rect.height / 8, transform: nil)
        case 4: return CGPath(ellipseIn: rect, transform: nil)
        default:
            let path = CGMutablePath()
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
            if chance(0.5) { path.closeSubpath() }
            return path
        }
    }

    private func animate(_ layer: CALayer, _ keys: [String]) {
        for key in keys where chance(0.4) {
            let animation: CAPropertyAnimation
            if chance(0.5) {
                let frames = CAKeyframeAnimation(keyPath: key)
                let count = Int.random(in: 1...5, using: &random)
                frames.values = (0..<count).map { _ in number(0...2) }
                if chance(0.5) { frames.keyTimes = (0..<count).map { NSNumber(value: Double($0) / Double(max(1, count - 1))) } }
                if chance(0.3) { frames.calculationMode = .discrete }
                if chance(0.3) { frames.timingFunctions = (0..<max(0, count - 1)).map { _ in CAMediaTimingFunction(name: .easeInEaseOut) } }
                animation = frames
            } else if chance(0.3) {
                let spring = CASpringAnimation(keyPath: key)
                spring.fromValue = number(0...1)
                spring.toValue = number(0...2)
                animation = spring
            } else {
                let basic = CABasicAnimation(keyPath: key)
                basic.fromValue = number(0...1)
                basic.toValue = number(0...2)
                animation = basic
            }
            animation.beginTime = chance(0.1) ? 0 : 100 + number(-1...1)
            animation.duration = number(0.25...2)
            animation.speed = Float(pick([1, 1, 2, 0.5]))
            animation.timeOffset = pick([0, 0, 0.25])
            animation.autoreverses = chance(0.3)
            animation.repeatCount = pick([0, 0, 2, 0.5, .infinity])
            animation.repeatDuration = pick([0, 0, 0, 1.5])
            animation.fillMode = pick([.removed, .forwards, .backwards, .both])
            animation.isRemovedOnCompletion = false
            if chance(0.3) { animation.timingFunction = CAMediaTimingFunction(name: .easeIn) }
            layer.add(animation, forKey: key)
        }
    }

    private func shape(mask: Bool = false) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.path = path()
        layer.fillColor = chance(mask ? 0.9 : 0.7) ? (mask && chance(0.8) ? CGColor(gray: 0, alpha: 1) : color()) : nil
        if chance(mask ? 0.1 : 0.6) {
            layer.strokeColor = color()
            layer.lineWidth = CGFloat(number(0...6))
            layer.lineCap = pick([.butt, .round, .square])
            layer.lineJoin = pick([.miter, .round, .bevel])
            layer.miterLimit = CGFloat(pick([10, 0.5, 3]))
            if chance(0.5) { layer.strokeStart = CGFloat(number(-0.25...1)) ; layer.strokeEnd = CGFloat(number(0...1.25)) }
            if chance(0.4) { layer.lineDashPattern = pick([[4, 2], [0, 0], [3, -1], [5]]); layer.lineDashPhase = CGFloat(number(0...3)) }
        }
        layer.fillRule = pick([.nonZero, .evenOdd])
        if !mask { animate(layer, ["strokeStart", "strokeEnd", "lineWidth", "lineDashPhase", "opacity", "transform.rotation", "transform.scale"]) }
        return layer
    }

    private func gradient() -> CALayer {
        let layer = CAGradientLayer()
        let count = Int.random(in: 1...5, using: &random)
        layer.colors = (0..<count).map { _ in color() }
        if chance(0.6) { layer.locations = (0..<(chance(0.8) ? count : count + 1)).map { _ in NSNumber(value: number(-0.25...1.25)) } }
        layer.type = pick([.axial, .radial, .conic])
        layer.startPoint = CGPoint(x: number(0...1), y: number(0...1))
        layer.endPoint = CGPoint(x: number(0...1), y: number(0...1))
        return layer
    }

    private func material() -> CALayer {
        if chance(0.3) {
            let view = NSVisualEffectView(frame: box())
            view.wantsLayer = true
            view.blendingMode = chance(0.7) ? .withinWindow : .behindWindow
            view.appearance = NSAppearance(named: chance(0.5) ? .aqua : .darkAqua)
            views.append(view)
            if let layer = view.layer { return layer }
        }
        if chance(0.3), let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: number(0...9)]),
           let controls = CIFilter(name: "CIColorControls", parameters: [kCIInputSaturationKey: number(0...2), kCIInputBrightnessKey: number(0...1)]) {
            let layer = CALayer()
            layer.backgroundFilters = [blur, controls]
            return layer
        }
        return LoomGlassLayer()
    }

    private func layer(_ depth: Int) -> CALayer {
        let made: CALayer
        switch Int.random(in: 0..<10, using: &random) {
        case 0...3: made = shape()
        case 4, 5: made = gradient()
        case 6 where depth > 0:
            let group = CAReplicatorLayer()
            group.instanceCount = Int.random(in: 0...5, using: &random)
            group.instanceTransform = CATransform3DMakeTranslation(CGFloat(number(0...20)), CGFloat(number(0...20)), 0)
            if chance(0.6) { group.instanceColor = color() }
            group.instanceRedOffset = Float(number(-0.5...0.5))
            group.instanceGreenOffset = Float(number(-0.5...0.5))
            group.instanceAlphaOffset = Float(number(-0.5...0.25))
            group.instanceDelay = pick([0, 0.125, 0.25])
            made = group
        case 7, 8: made = material()
        default: made = CALayer()
        }
        made.frame = box()
        if chance(0.4) { made.backgroundColor = color() }
        if chance(0.2) { made.cornerRadius = 6 }
        if chance(0.2) { made.masksToBounds = true }
        if chance(0.2) { made.isGeometryFlipped = true }
        if chance(0.2) { made.transform = CATransform3DMakeScale(CGFloat(pick([0.5, 1.5, 2])), CGFloat(pick([0.5, 1.5, 2])), 1) }
        if chance(0.3) {
            let mask = shape(mask: true)
            mask.frame = chance(0.5) ? made.bounds : box()
            if chance(0.2) { mask.masksToBounds = true }
            if chance(0.1) { mask.cornerRadius = 4 }
            if chance(0.1) { mask.opacity = 0.5 }
            made.mask = mask
        }
        if depth > 0 { for _ in 0..<Int.random(in: 0...3, using: &random) { made.addSublayer(layer(depth - 1)) } }
        return made
    }

    private func drawn(_ root: CALayer, _ hook: GPUIMirrorHook, _ time: Double) -> [String] {
        let mirror = GPUIMirror(), sink = GPUIRecordingSink()
        mirror.hook = hook
        _ = mirror.frame(root: root, size: root.bounds.size, scale: 2, time: time, sink: sink)
        return mirror.items.map { item in
            guard case var .path(path) = item else { return "\(item)" }
            let commands = sink.paths[path.resource] ?? []
            path.resource = GPUIResource(handle: 0)
            return "\(path) \(commands)"
        }
    }

    func testRandomTreesDrawTheSame() {
        var kinds: [String: Int] = [:], compared = 0, moving = 0, unstable = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for seed in 0..<4000 {
            random = Seeded(state: UInt64(seed) &* 7919)
            autoreleasepool {
                views = []
                let root = CALayer()
                root.frame = CGRect(x: 0, y: 0, width: 160, height: 120)
                root.isGeometryFlipped = chance(0.8)
                if chance(0.6) { root.backgroundColor = color() }
                for _ in 0..<4 { root.addSublayer(layer(2)) }
                var last: [String]?
                for time in [99.5, 100.375, 101.5] {
                    let old = drawn(root, OldMirrorShapes(), time), new = drawn(root, GPUIMirrorShapes(), time), again = drawn(root, OldMirrorShapes(), time)
                    guard old == again else { unstable += 1; continue }
                    XCTAssertEqual(old, new, "seed \(seed) time \(time)")
                    compared += new.count
                    if let last, last != new { moving += 1 }
                    last = new
                    for item in new { kinds[String(item.prefix { $0 != "(" && $0 != " " }), default: 0] += 1 }
                }
            }
        }
        print("PARITY compared \(compared) items, moving \(moving), unstable \(unstable), kinds \(kinds)")
        XCTAssertGreaterThan(compared, 10_000)
        XCTAssertGreaterThan(moving, 100)
    }

    func testRoundedPathsAreFoundTheSame() {
        var found = 0
        for seed in 0..<20_000 {
            random = Seeded(state: UInt64(seed) &* 104_729)
            let path = path()
            let old = oldRoundedPath(path), new = gpuiRoundedPath(path)
            XCTAssertEqual(old?.0, new?.0)
            XCTAssertEqual(old?.1, new?.1)
            if new != nil { found += 1 }
        }
        print("PARITY outlines found \(found) of 20000")
        XCTAssertGreaterThan(found, 1000)
    }
}
#endif
