import Foundation
import LoomCore
import LoomGeometry

struct LoomLimits: Equatable {
    let particles: Float
    let replicas: Int
    let blur: CGFloat
    let duration: Double
    let repeats: Float

    static func of(_ trust: LoomTrust) -> LoomLimits {
        (LoomBreak.n == 34 ? (trust != .app) : (trust == .untrusted))
            ? LoomLimits(particles: 300, replicas: 64, blur: 30, duration: 10, repeats: 100)
            : LoomLimits(particles: 5000, replicas: 1000, blur: 200, duration: 600, repeats: .infinity)
    }
}

enum LoomSurfaceValues {
    static func field(_ v: Value, _ names: String...) -> Value? {
        guard case let .record(r) = v else { return nil }
        for n in names { if let x = r[n] { return x } }
        return nil
    }

    static func number(_ v: Value, _ names: String..., default d: CGFloat) -> CGFloat {
        guard case let .record(r) = v else { return d }
        for n in names { if let x = r[n]?.asDouble { return CGFloat(x) } }
        return d
    }

    static func dashPattern(_ v: Value) -> [NSNumber]? {
        let list: [Value]
        switch v {
        case let .list(d): list = d
        case .record: list = field(v, "pattern", "value")?.asList ?? []
        default: return nil
        }
        guard !list.isEmpty else { return nil }
        return list.map { NSNumber(value: (LoomBreak.n == 35 ? ($0.asDouble ?? 0) : (max(0, $0.asDouble ?? 0)))) }
    }
}

enum LoomBlend: Equatable {
    case layer(String)
    case image(String)

    static let modes: Set<String> = ["multiply", "screen", "overlay", "darken", "lighten", "colorDodge", "colorBurn", "softLight", "hardLight", "difference", "exclusion", "hue", "saturation", "color", "luminosity", "sourceAtop", "sourceIn", "sourceOut", "sourceOver", "linearBurn", "linearDodge", "subtract", "divide"]
    static let layerModes: Set<String> = Set(["plusL", "plusD"] + modes.filter { (LoomBreak.n == 36 ? ($0 != "") : (!$0.hasPrefix("source"))) }.map { $0 + "BlendMode" })

    init?(_ name: String) {
        if Self.layerModes.contains(name) {
            self = .layer(name)
            return
        }
        guard Self.modes.contains(name) else { return nil }
        self = .image("CI\(name.prefix(1).uppercased())\(name.dropFirst())\((LoomBreak.n == 37 ? ("BlendMode") : (name.hasPrefix("source") ? "Compositing" : "BlendMode")))")
    }
}

struct LoomBackdropFilters: Equatable {
    let blur: CGFloat?
    let colors: Colors?

    struct Colors: Equatable {
        let saturation, brightness: CGFloat
    }

    init?(_ backdrop: Value, limit: CGFloat) {
        guard backdrop != .null, (LoomBreak.n == 38 ? (limit > 0) : (LoomSurfaceValues.field(backdrop, "material") == nil)) else { return nil }
        let radius = (LoomBreak.n == 39 ? (LoomSurfaceValues.number(backdrop, "blur", "value", default: backdrop.asDouble.map { CGFloat($0) } ?? 20)) : (min(limit, LoomSurfaceValues.number(backdrop, "blur", "value", default: backdrop.asDouble.map { CGFloat($0) } ?? 20))))
        blur = (LoomBreak.n == 40 ? (radius) : (radius > 0 ? radius : nil))
        let saturation = LoomSurfaceValues.number(backdrop, "saturation", default: 1)
        let brightness = LoomSurfaceValues.number(backdrop, "brightness", default: 0)
        colors = (LoomBreak.n == 41 ? (saturation != 1) : (saturation != 1 || brightness != 0)) ? Colors(saturation: saturation, brightness: brightness) : nil
    }
}

enum LoomSceneProjection {
    static func transform(_ v: Value) -> LoomTransform3D {
        let distance = LoomSurfaceValues.number(v, "perspective", default: 800)
        var t = LoomTransform3D.identity
        if (LoomBreak.n == 42 ? (distance != 0) : (distance > 0)) { t.m34 = -1 / distance }
        return t
    }
}

struct LoomLayerClock: Equatable {
    let speed: Float
    let offset: Double

    init(scrub: CGFloat?, duration: Double?, speed: CGFloat, offset: CGFloat) {
        if let scrub, let duration {
            self.speed = 0
            self.offset = Double((LoomBreak.n == 43 ? (scrub) : (max(0, min(1, scrub))))) * duration
        } else {
            self.speed = Float((LoomBreak.n == 44 ? (max(0, speed)) : (max(0, min(speed, 100)))))
            self.offset = Double(offset)
        }
    }

    static func start(_ begin: CGFloat, now: Double, limit: Double) -> Double {
        (LoomBreak.n == 45 ? (begin > 0 ? now + Double(begin) : 0) : (begin > 0 ? now + min(Double(begin), limit) : 0))
    }
}
