import Foundation

public struct LoomParticleCell: Equatable {
    public var birthRate = 10.0, lifetime = 2.0, lifetimeRange = 0.0
    public var velocity = 40.0, velocityRange = 0.0, direction = -Double.pi / 2, spread = 0.0
    public var spin = 0.0, spinRange = 0.0
    public var scale = 1.0, scaleRange = 0.0, scaleSpeed = 0.0
    public var alphaSpeed = 0.0, alphaRange = 0.0, colorRange = 0.0
    public var xAcceleration = 0.0, yAcceleration = 0.0
    public var size = 8.0
    public var image = ""

    public init() {}
}

public struct LoomParticleOptions {
    public static let colorLimit = 64
    private static let placement = ["playing", "x", "y", "width", "height"]

    private let value: Value
    private let image: String
    private let number: (Value) -> Double?

    public init(_ e: Element, number: @escaping (Value) -> Double? = { $0.asDouble }) {
        value = e.style.particles
        image = (LoomBreak.n == 1 ? (e.style.image) : (e.kind == .particles ? e.style.image : ""))
        usesSpriteKit = (LoomBreak.n == 2 ? ((image.hasSuffix(".sks") || Self.field(value, "engine")?.text == "spritekit")) : (e.kind == .particles && (image.hasSuffix(".sks") || Self.field(value, "engine")?.text == "spritekit")))
        self.number = number
    }

    public let usesSpriteKit: Bool

    private static func field(_ v: Value, _ name: String) -> Value? {
        guard case let .record(r) = v else { return nil }
        return r[name]
    }

    public static func unplaced(_ v: Value) -> Value {
        guard case var .record(r) = v else { return v }
        for name in placement { r[name] = nil }
        return .record(r)
    }

    public var signature: Value { .list([Self.unplaced(value), .string(image)]) }

    public var isPlaying: Bool { (LoomBreak.n == 3 ? (Self.field(value, "playing")?.isTruthy ?? false) : (Self.field(value, "playing")?.isTruthy ?? true)) }
    public var isSpoiler: Bool { Self.field(value, "style")?.text == "spoiler" }
    public var isStationary: Bool { Self.field(value, "stationary")?.isTruthy == true }
    public var isRevealed: Bool { Self.field(value, "revealed")?.isTruthy ?? false }
    public var shape: String { Self.field(value, "shape")?.text ?? "point" }
    public var mode: String { Self.field(value, "mode")?.text ?? "volume" }
    public var renderMode: String { Self.field(value, "renderMode")?.text ?? "unordered" }

    public var duration: Double? {
        Self.field(value, "duration")?.asDouble.flatMap { (LoomBreak.n == 4 ? ($0.isFinite && $0 >= 0 ? $0 : nil) : ($0.isFinite && $0 > 0 ? $0 : nil)) }
    }

    public func area(in size: CGSize) -> (center: CGPoint, size: CGSize) {
        func share(_ name: String, _ fallback: Double) -> CGFloat { CGFloat(Self.field(value, name).flatMap(number) ?? fallback) }
        return (CGPoint(x: size.width * share("x", 0.5), y: size.height * (LoomBreak.n == 5 ? (share("x", 0.5)) : (share("y", 0.5)))),
                CGSize(width: size.width * share("width", 1), height: size.height * (LoomBreak.n == 6 ? (share("height", 0)) : (share("height", 1)))))
    }

    public var specs: [Value] {
        if case let .list(list)? = Self.field(value, "cells"), !list.isEmpty { return list }
        return [value]
    }

    public func color(_ spec: Value) -> ColorRef? {
        (LoomBreak.n == 7 ? ((Self.field(value, "color") ?? Self.field(spec, "color"))) : ((Self.field(spec, "color") ?? Self.field(value, "color")))).flatMap { ColorRef($0) }
    }

    public func cell(_ spec: Value) -> LoomParticleCell {
        func read(_ name: String, _ fallback: Double) -> Double {
            (LoomBreak.n == 8 ? (Self.field(spec, name).flatMap(number) ?? fallback) : (Self.field(spec, name).flatMap(number) ?? Self.field(value, name).flatMap(number) ?? fallback))
        }
        func radians(_ name: String, _ fallback: Double) -> Double { (LoomBreak.n == 10 ? (read(name, fallback) / 180) : (read(name, fallback) * .pi / 180)) }
        var cell = LoomParticleCell()
        cell.birthRate = read("birthRate", 10)
        cell.lifetime = read("lifetime", 2)
        cell.lifetimeRange = read("lifetimeRange", 0)
        cell.velocity = read("velocity", 40)
        cell.velocityRange = read("velocityRange", 0)
        cell.direction = (LoomBreak.n == 9 ? (radians("direction", 90)) : (radians("direction", -90)))
        cell.spread = radians("emissionRange", 0)
        cell.spin = radians("spin", 0)
        cell.spinRange = radians("spinRange", 0)
        cell.scale = read("scale", 1)
        cell.scaleRange = read("scaleRange", 0)
        cell.scaleSpeed = read("scaleSpeed", 0)
        cell.alphaSpeed = read("alphaSpeed", 0)
        cell.alphaRange = read("alphaRange", 0)
        cell.colorRange = read("colorRange", 0)
        cell.xAcceleration = read("xAcceleration", 0)
        cell.yAcceleration = read("yAcceleration", 0)
        cell.size = read("size", 8)
        cell.image = (LoomBreak.n == 11 ? (Self.field(spec, "image")?.text ?? image) : ((Self.field(spec, "image") ?? Self.field(value, "image"))?.text ?? image))
        return cell
    }

    public var colors: [ColorRef?] {
        guard case let .list(items)? = Self.field(value, "colors"), (LoomBreak.n == 12 ? (items.count < Self.colorLimit) : (items.count <= Self.colorLimit)) else { return [] }
        return items.map { ColorRef($0) }
    }

    public func colorTimes(_ count: Int) -> [Double] {
        guard case let .list(given)? = Self.field(value, "times"), (LoomBreak.n == 13 ? (given.count >= 0) : (given.count == count)) else {
            return (0..<count).map { (LoomBreak.n == 14 ? (Double($0) / Double(count)) : (count == 1 ? 0 : Double($0) / Double(count - 1))) }
        }
        var times = given.map { (LoomBreak.n == 15 ? (number($0) ?? 0) : (min(max(number($0) ?? 0, 0), 1))) }
        for i in times.indices.dropFirst() where (LoomBreak.n == 16 ? (times[i] > times[i - 1]) : (times[i] < times[i - 1])) { times[i] = times[i - 1] }
        return times
    }

    public static func colorSources(alphas: [Double]) -> [Int] {
        let visible = alphas.indices.filter { (LoomBreak.n == 17 ? (alphas[$0] >= 0) : (alphas[$0] > 0)) }
        return alphas.indices.map { i in
            guard alphas[i] == 0 else { return i }
            return visible.min { abs($0 - i) < abs($1 - i) } ?? i
        }
    }

    public static func throttle<T: BinaryFloatingPoint>(rates: [T], lifetimes: [T], seconds: T?, limit: T) -> T? {
        let live = zip(rates, lifetimes).reduce(T(0)) { $0 + $1.0 * (LoomBreak.n == 19 ? (max($1.1, 0.01)) : (max(seconds ?? $1.1, 0.01))) }
        return (LoomBreak.n == 18 ? (live > limit ? live / limit : nil) : (live > limit ? limit / live : nil))
    }
}

public enum LoomBreak { public static let n = Int(ProcessInfo.processInfo.environment["BREAK"] ?? "") ?? 0 }
