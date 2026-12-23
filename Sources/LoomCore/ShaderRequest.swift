import Foundation
import LoomGeometry

public struct LoomShaderRequest: Equatable {
    public let name: String
    public private(set) var arguments: [Value] = []
    public private(set) var animated = false
    public private(set) var fill = false
    public private(set) var still = false
    public private(set) var tweensArguments = false
    public private(set) var passes: Value?
    public private(set) var instances: Value?
    public private(set) var namesInstances = false
    public private(set) var textures: Value?
    public private(set) var clock = Value.null

    public init(_ value: Value) {
        guard case let .record(fields) = value else {
            name = value.text
            return
        }
        name = fields["value"]?.text ?? ""
        arguments = fields["args"]?.asList ?? []
        animated = fields["animated"]?.isTruthy ?? false
        fill = fields["fill"]?.isTruthy ?? false
        still = fields["still"]?.isTruthy ?? false
        tweensArguments = fields["animatesArgs"]?.isTruthy ?? false
        passes = fields["passes"].flatMap { $0 == .null ? nil : $0 }
        instances = fields["instances"].flatMap { $0 == .null ? nil : $0 }
        namesInstances = fields["instances"] != nil
        textures = fields["textures"]
        clock = fields["clock"] ?? .null
    }

    public func isAllowed(trusted: Bool) -> Bool {
        trusted || textures == nil && LoomShaderCode.curated.contains(name)
    }
}

public enum LoomShaderUniforms {
    public static let slots = 8
    public static let floats = slots * 4
    public static let timePeriod = 3600.0

    public static func pack(_ values: [Value], number: (Value) -> Float = { Float($0.asDouble ?? 0) }, color: (Value) -> SIMD4<Float>?) -> [Float] {
        var out = [Float](repeating: 0, count: floats)
        for (slot, value) in values.prefix(slots).enumerated() {
            switch value {
            case .int, .double, .bool:
                out[slot * 4] = number(value)
            case let .list(items):
                for (j, item) in items.prefix(4).enumerated() { out[slot * 4 + j] = number(item) }
            case .string:
                if let color = color(value) { set(color, slot: slot, in: &out) }
            default:
                break
            }
        }
        return out
    }

    public static func bounded(_ arguments: [Float]) -> [Float] {
        let limit = LoomShaderCode.maxUntrustedArgument
        return arguments.map { $0.isFinite ? max(-limit, min(limit, $0)) : 0 }
    }

    public static func value(slot: Int, of arguments: [Float]) -> SIMD4<Float> {
        let offset = slot * 4
        return SIMD4(arguments[offset], arguments[offset + 1], arguments[offset + 2], arguments[offset + 3])
    }

    public static func set(_ value: SIMD4<Float>, slot: Int, in arguments: inout [Float]) {
        for j in 0..<4 { arguments[slot * 4 + j] = value[j] }
    }

    public static func seconds(_ time: Double) -> Float { Float(time.truncatingRemainder(dividingBy: timePeriod)) }

    public static func pixels(_ size: CGSize, scale: CGFloat) -> (width: Int, height: Int)? {
        guard let width = Int(exactly: (size.width * scale).rounded(.up)), let height = Int(exactly: (size.height * scale).rounded(.up)),
              width > 0, height > 0 else { return nil }
        return (width, height)
    }

    public static func block(size: CGSize, scale: CGFloat, time: Float, arguments: [Float]) -> [Float] {
        [Float(size.width), Float(size.height), time, Float(scale)] + arguments
            + [Float(scale), Float(scale), Float((size.width * scale).rounded(.up)), Float((size.height * scale).rounded(.up))]
    }
}
