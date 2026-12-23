import Foundation

package struct ConfirmationParticleValue: Equatable {
    package var x: Float
    package var y: Float
    package var z: Float
    package var w: Float

    package init(_ x: Float = 0, _ y: Float = 0, _ z: Float = 0, _ w: Float = 0) {
        (self.x, self.y, self.z, self.w) = (x, y, z, w)
    }
}

package struct ConfirmationParticleSprite: Equatable {
    package var x, y, radius, alpha, shade: Float
}

package struct ConfirmationParticleInput {
    package var size: CGSize
    package var progress: CGFloat
    package var steps: Int
    package var delta: Double
    package var reducedMotion: Bool
    package var emitting: Bool

    package init(size: CGSize, progress: CGFloat, steps: Int = 1, delta: Double = 1 / 60, reducedMotion: Bool = false, emitting: Bool = true) {
        (self.size, self.progress, self.steps) = (size, progress, steps)
        (self.delta, self.reducedMotion, self.emitting) = (delta, reducedMotion, emitting)
    }
}

package struct ConfirmationParticleFrame: Equatable {
    package var values: [ConfirmationParticleValue]
    package var sprites: [ConfirmationParticleSprite]
    package var spriteBuffer: [Float]
    package var width: Float
    package var height: Float

    package var count: Int { values.count }

    package subscript(index: Int) -> ConfirmationParticleValue { values[index] }
    package subscript(range: ClosedRange<Int>) -> ArraySlice<ConfirmationParticleValue> { values[range] }
    package subscript(range: Range<Int>) -> ArraySlice<ConfirmationParticleValue> { values[range] }
}

package struct ConfirmationParticleUniforms: Equatable {
    package static let shimmerPeriod = 1.6
    package let color, view, caption, track: ConfirmationParticleValue

    package init(size: CGSize, scale: CGFloat, time: TimeInterval, color: (red: CGFloat, green: CGFloat, blue: CGFloat), caption: CGRect, canvas: CGSize?, origin: CGPoint) {
        let canvas = canvas ?? CGSize(width: size.width, height: size.height + ConfirmationParticles.overflow * 2)
        func value(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ w: CGFloat) -> ConfirmationParticleValue { .init(Float(x), Float(y), Float(z), Float(w)) }
        self.color = value(color.red, color.green, color.blue, 1)
        view = value(canvas.width, canvas.height, scale, CGFloat(time.truncatingRemainder(dividingBy: Self.shimmerPeriod)))
        self.caption = value(caption.origin.x, caption.origin.y, caption.size.width, caption.size.height)
        track = value(origin.x, origin.y, size.width, size.height)
    }
}

package final class ConfirmationParticles {
    package static let overflow: CGFloat = 24
    package static let instanceCount = 120 * 64 + 120 * 32
    package static let particleQueue = DispatchQueue(label: "LockdownConfirmation.particles", qos: .userInteractive)
    private var births = [ConfirmationParticleValue](repeating: ConfirmationParticleValue(0, -100, 0, 0), count: 242)
    private var time: Float = 0
    private var cursor = 1
    private var previousEdge: CGFloat = 0

    package init() {}

    package func advance(size: CGSize, progress: CGFloat, steps: Int, delta: Double = 1 / 60, reduced: Bool = false, emitting: Bool = true) -> ConfirmationParticleFrame {
        advance(ConfirmationParticleInput(size: size, progress: progress, steps: steps, delta: delta, reducedMotion: reduced, emitting: emitting))
    }

    package func advance(_ input: ConfirmationParticleInput) -> ConfirmationParticleFrame {
        let size = input.size
        let progress = input.progress
        time += Float(min(input.delta, 0.05) * Double(input.steps))
        let edge = progress > 0 ? 23 + (size.width - 46) * progress : 0
        for column in 0..<120 {
            let x = size.width * (CGFloat(column) + 0.5) / 120
            if x >= edge, x < previousEdge {
                births[122 + column] = ConfirmationParticleValue(time, 1, 0, 0)
            } else if x < edge {
                births[122 + column] = ConfirmationParticleValue(0, 0, 0, 0)
            }
        }
        previousEdge = edge
        births[0] = ConfirmationParticleValue(Float(edge), time, Float(progress), input.reducedMotion ? 1 : 0)
        births[cursor] = ConfirmationParticleValue(Float(edge), time, Float(progress), input.emitting && !input.reducedMotion && progress > 0 && progress < 1 ? 1 : 0)
        cursor = cursor % 120 + 1
        let width = Float(size.width)
        let height = Float(size.height)
        let sprites = Self.sprites(births: births, width: width, height: height)
        var spriteBuffer = [Float](repeating: 0, count: sprites.count * 8)
        for index in sprites.indices {
            let sprite = sprites[index]
            let offset = index * 8
            spriteBuffer[offset] = sprite.x
            spriteBuffer[offset + 1] = sprite.y
            spriteBuffer[offset + 2] = sprite.radius
            spriteBuffer[offset + 3] = sprite.alpha
            spriteBuffer[offset + 4] = sprite.shade
        }
        return ConfirmationParticleFrame(values: births, sprites: sprites, spriteBuffer: spriteBuffer, width: width, height: height)
    }

    private static func hash(_ n: Float) -> Float {
        let value = sin(n * 127.1) * 43758.5453
        return value - floor(value)
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func step(_ edge: Float, _ x: Float) -> Float {
        x < edge ? 0 : 1
    }

    private static func sprites(births: [ConfirmationParticleValue], width: Float, height: Float) -> [ConfirmationParticleSprite] {
        var sprites: [ConfirmationParticleSprite] = []
        sprites.reserveCapacity(instanceCount)
        let time = births[0].y
        let reduced = births[0].w
        for iid in 0..<instanceCount {
            let restoring = iid >= 7680
            let column = restoring ? (iid - 7680) / 32 : 0
            let restoration = births[122 + column]
            let birth = restoring ? ConfirmationParticleValue((Float(column) + 0.5) * width / 120, restoration.x, 0.5, restoration.y) : births[1 + iid / 64]
            let age = time - birth.y
            let r = hash(Float(iid) + birth.y * 11)
            let seed = r * 60
            let strength = 1 + birth.z * 2
            let life = 0.65 + r * 0.85
            let originX = birth.x - 4 + hash(seed + 2) * 8
            let originY = hash(seed + 3) * height
            let curlX = sin(age * 7 + seed) * age * 5 * strength
            let curlY = cos(age * 5 + seed) * age * 5 * strength
            var motionX = (r - 0.5) * 24 * age + curlX
            var motionY = (12 + r * 16) * age + 12 * age * age + curlY
            var restoreFade: Float = 1
            if restoring {
                let targetX = birth.x + (hash(seed + 8) - 0.5) * width / 120
                let targetY = hash(seed + 3) * height
                let stagger = hash(floor(targetY * 0.5) + Float(column)) * 0.045
                let t = max(0, age - stagger)
                let response = exp(-t * 16) * (cos(t * 18) + 0.35 * sin(t * 18))
                let displacementX = (r - 0.5) * 38
                let displacementY = 18 + hash(seed + 4) * 35
                motionX = targetX + displacementX * response - originX
                motionY = targetY + displacementY * response - originY
                restoreFade = (1 - smoothstep(0.20, 0.32, t)) * step(0, age) * (1 - reduced)
            }
            let radius = (0.22 + r * 0.48) * (0.85 + 0.15 * sin(age * 19 + seed))
            let flicker = sin(age * 23 + seed)
            let alpha = min(max(restoreFade * birth.w * (1 - reduced) * step(Float(iid % 64), 23 + birth.z * 40) * (1 - smoothstep(0.15, life, age)) * (0.55 + 0.45 * flicker * flicker), 0), 1)
            sprites.append(ConfirmationParticleSprite(x: originX + motionX, y: originY + motionY, radius: radius, alpha: alpha, shade: 0.55 + r * 0.35))
        }
        return sprites
    }
}
