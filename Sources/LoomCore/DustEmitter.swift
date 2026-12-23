import Foundation
import LoomGeometry

public struct LoomDustEmitter: Equatable {
    public enum Amount: Equatable {
        case number(Double)
        case whole(Int)
        case flag(Bool)
        case numbers([Double])
        case text(String)
        case point(CGPoint)
    }

    public struct Setting: Equatable {
        public let key: String
        public let amount: Amount

        init(_ key: String, _ amount: Amount) {
            self.key = key
            self.amount = amount
        }
    }

    public struct Behavior: Equatable {
        public let type: String
        public let settings: [Setting]
    }

    public static let mostBirths = 100_000.0
    public static let speck = (pixels: 4.0, contentsScale: 1.8, scale: 0.5)
    public static let alphaOverLife: [Double] = [0, 0, 1, 0, -1]

    public let lifetime: Double
    public let speedRange: Double
    public let mass: Double
    public let massRange: Double
    public let shape: String
    public let behaviors: [Behavior]
    public let tuning: [Setting]

    static let finger = Behavior(type: "simpleAttractor", settings: [Setting("name", .text("fingerAttractor"))])
    static let restingFinger = [Setting("fingerAttractor.stiffness", .number(4)), Setting("fingerAttractor.enabled", .flag(false))]

    static func twinkle(times: Int) -> Behavior {
        let values = Array(repeating: alphaOverLife, count: times).flatMap { $0 }
        return Behavior(type: "valueOverLife", settings: [
            Setting("keyPath", .text("color.alpha")), Setting("values", .numbers(values)), Setting("additive", .flag(true))
        ])
    }

    public static var speckSide: Double { speck.pixels / speck.contentsScale * speck.scale }

    public static func glow(_ age: Double) -> Double {
        let last = alphaOverLife.count - 1, place = max(0, min(1, age)) * Double(last)
        let index = min(last - 1, Int(place)), from = alphaOverLife[index]
        return from + (alphaOverLife[index + 1] - from) * (place - Double(index))
    }

    public static func births<Rate: BinaryFloatingPoint>(area: Rate, density: Double, most: Rate? = nil) -> Rate {
        min(Rate(mostBirths), area * Rate(density), most ?? .infinity)
    }

    public static func pull(_ size: CGSize) -> (radius: CGFloat, falloff: CGFloat) {
        let radius = max(size.width, size.height)
        return (radius, radius * -0.5)
    }
}

public enum LoomTextDust {
    public static let density = 0.35
    public static let margin: CGFloat = 2
    public static let hideDuration = 0.2
    public static let revealDuration = 0.2
    public static let emitter = LoomDustEmitter(
        lifetime: 1, speedRange: 20, mass: 3, massRange: 2, shape: "rectangles",
        behaviors: [LoomDustEmitter.finger, LoomDustEmitter.twinkle(times: 1)], tuning: LoomDustEmitter.restingFinger)

    public static func word(_ rect: CGRect) -> CGRect? {
        let word = rect.insetBy(dx: margin, dy: margin)
        return word.isNull ? nil : word
    }
}
