import Foundation
import LoomGame
import LoomGeometry
import LoomSIMD

public struct LoomGameCamera: Equatable {
    public private(set) var target = ""
    public private(set) var fixed: SIMD2<Float>?
    public private(set) var zoom: Float = 1
    public private(set) var boundsRect: SIMD4<Float>?

    public init(_ value: Value, world: CGSize?, rig: inout LoomCameraRig) {
        rig.smoothing = 0.15
        rig.deadZone = .zero
        rig.lookAhead = .zero
        rig.lookAheadSmoothing = 0.3
        rig.shakeAmplitude = SIMD3(10, 10, 0)
        rig.shakeDecay = 1.6
        var kind = value.asString ?? "follow"
        if case let .record(fields) = value {
            kind = fields["case"]?.asString ?? kind
            target = fields["_0"]?.asString ?? ""
            rig.smoothing = Self.number(fields["smoothing"], 0.15, 0...5)
            if let zone = Self.point(fields["deadZone"]) { rig.deadZone = SIMD3(abs(zone.x), abs(zone.y), 0) }
            if let ahead = Self.point(fields["lookAhead"]) {
                rig.lookAhead = SIMD3(ahead.x, ahead.y, 0)
            } else if let ahead = fields["lookAhead"]?.asDouble, ahead.isFinite {
                rig.lookAhead = SIMD3(Float(ahead), 0, 0)
            }
            rig.lookAheadSmoothing = Self.number(fields["lookAheadSmoothing"], 0.3, 0...5)
            zoom = Self.number(fields["zoom"], 1, 0.1...8)
            if let shake = fields["shake"]?.asDouble, shake.isFinite {
                let reach = Float(max(0, min(shake, 400)))
                rig.shakeAmplitude = SIMD3(reach, reach, 0)
            }
            rig.shakeDecay = Self.number(fields["shakeDecay"], 1.6, 0.01...20)
            if let bounds = fields["bounds"]?.asList, bounds.count == 4 {
                let n = bounds.map { Float($0.asDouble ?? 0) }
                if n.allSatisfy(\.isFinite), n[2] > 0, n[3] > 0 { boundsRect = SIMD4(n[0], n[1], n[2], n[3]) }
            }
            if kind == "fixed" { fixed = Self.point(fields["at"]) ?? Self.point(fields["_0"]) }
        }
        if kind == "fixed", fixed == nil { fixed = .zero }
        if boundsRect == nil, let world { boundsRect = SIMD4(0, 0, Float(world.width), Float(world.height)) }
        rig.boundsMin = boundsRect.map { SIMD3($0.x, $0.y, 0) }
        rig.boundsMax = boundsRect.map { SIMD3($0.x + $0.z, $0.y + $0.w, 0) }
    }

    private static func number(_ value: Value?, _ fallback: Float, _ range: ClosedRange<Float>) -> Float {
        guard let number = value?.asDouble, number.isFinite else { return fallback }
        return min(max(Float(number), range.lowerBound), range.upperBound)
    }

    private static func point(_ value: Value?) -> SIMD2<Float>? {
        guard let list = value?.asList, list.count == 2, let x = list[0].asDouble, let y = list[1].asDouble, x.isFinite, y.isFinite else { return nil }
        return SIMD2(Float(max(-20_000, min(20_000, x))), Float(max(-20_000, min(20_000, y))))
    }
}

public struct LoomGameView: Equatable {
    public var center: CGPoint
    public var zoom: Float
    public var size: CGSize

    public init(center: CGPoint, zoom: Float, size: CGSize) {
        self.center = center
        self.zoom = zoom
        self.size = size
    }

    private var scale: CGFloat { CGFloat(zoom) }

    public static func snapped(_ center: CGPoint, zoom: CGFloat, scale: CGFloat) -> CGPoint {
        CGPoint(x: (center.x * zoom * scale).rounded() / (zoom * scale), y: (center.y * zoom * scale).rounded() / (zoom * scale))
    }

    public var offset: CGPoint { CGPoint(x: -scale * (center.x - size.width / 2), y: -scale * (center.y - size.height / 2)) }

    public var origin: CGPoint { CGPoint(x: center.x - size.width / 2 / scale, y: center.y - size.height / 2 / scale) }

    public var visible: CGRect {
        let width = size.width / scale, height = size.height / scale
        return CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    public func content(_ point: CGPoint) -> CGPoint {
        CGPoint(x: center.x + (point.x - size.width / 2) / scale, y: center.y + (point.y - size.height / 2) / scale)
    }

    public func shown(_ point: SIMD2<Float>) -> SIMD2<Float> {
        (point - SIMD2(Float(center.x), Float(center.y))) * zoom + SIMD2(Float(size.width), Float(size.height)) / 2
    }
}
