import Foundation

package struct LoomConfettiPiece: Equatable {
    package fileprivate(set) var position: SIMD2<Float>
    package fileprivate(set) var velocity: SIMD2<Float>
    package fileprivate(set) var angle: Float
    package fileprivate(set) var spin: Float
    package fileprivate(set) var phase: Float
    package fileprivate(set) var flipSpeed: Float
    package fileprivate(set) var life: Float
    package let halfSize: SIMD2<Float>
    package let color: UInt32
    package let isRound: Bool

    fileprivate init(at place: (x: Float, y: Float, vx: Float, vy: Float), palette: [UInt32], random: () -> Float) {
        position = SIMD2(place.x, place.y)
        velocity = SIMD2(place.vx, place.vy)
        angle = random() * 2 * .pi
        spin = (random() - 0.5) * 16
        phase = random() * 2 * .pi
        flipSpeed = 6 + random() * 10
        life = 2.4 + random() * 1.6
        let kind = UInt32(random() * 3) % 3
        isRound = kind == 2
        let size = 4 + random() * 4
        halfSize = SIMD2(kind == 1 ? size * 0.35 : size * 0.6, kind == 2 ? size * 0.5 : size)
        let rgb = palette[Int(random() * Float(palette.count)) % palette.count]
        color = (rgb >> 16 & 0xFF) | (rgb & 0xFF00) | (rgb & 0xFF) << 16 | 0xFF00_0000
    }
}

package struct LoomConfettiInstance: Equatable {
    package let px: Float, py: Float
    package let axx: Float, axy: Float
    package let ayx: Float, ayy: Float
    package let color: UInt32
    package let shape: UInt32

    package init(_ piece: LoomConfettiPiece) {
        let c = cos(piece.angle), s = sin(piece.angle), flip = cos(piece.phase)
        let fade = min(1, piece.life / 0.6)
        func channel(_ shift: UInt32) -> UInt32 { UInt32(Float(piece.color >> shift & 0xFF) * fade) << shift }
        px = piece.position.x
        py = piece.position.y
        axx = c * piece.halfSize.x
        axy = s * piece.halfSize.x
        ayx = -s * piece.halfSize.y * flip
        ayy = c * piece.halfSize.y * flip
        color = channel(0) | channel(8) | channel(16) | UInt32(max(0, min(255, fade * 255))) << 24
        shape = piece.isRound ? 1 : 0
    }
}

package struct LoomConfettiTile: Equatable {
    package let center: SIMD2<Double>
    package let size: SIMD2<Double>
    package let angle: Double
    package let cornerRadius: Double

    package init(_ instance: LoomConfettiInstance) {
        let width = Double(hypot(instance.axx, instance.axy)), height = Double(hypot(instance.ayx, instance.ayy))
        center = SIMD2(Double(instance.px), Double(instance.py))
        size = SIMD2(width * 2, max(height * 2, 0.5))
        angle = Double(atan2(instance.axy, instance.axx))
        cornerRadius = instance.shape == 1 ? width : 0
    }

    package static func components(_ color: UInt32) -> (red: Double, green: Double, blue: Double, alpha: Double) {
        let alpha = Double(color >> 24) / 255, scale = alpha > 0 ? 1 / (alpha * 255) : 0
        return (Double(color & 0xFF) * scale, Double(color >> 8 & 0xFF) * scale, Double(color >> 16 & 0xFF) * scale, alpha)
    }
}

package struct LoomConfettiSurface: Equatable {
    package static let memoryCap = 24 << 20
    package static let framesInFlight = 3

    package let scale: Double
    package let drawable: SIMD2<Double>

    package init?(width: Double, height: Double, scale: Double) {
        guard (1...16_384).contains(width), (1...16_384).contains(height) else { return nil }
        var fitted = scale.isFinite ? min(max(1, scale), 8) : 1
        let perScale = width * height * 4 * Double(Self.framesInFlight)
        if perScale * (fitted * fitted) > Double(Self.memoryCap) {
            fitted = max(0.5, (Double(Self.memoryCap) / perScale).squareRoot())
        }
        self.scale = fitted
        drawable = SIMD2(min(16_384, max(1, floor(width * fitted))), min(16_384, max(1, floor(height * fitted))))
    }
}

package final class LoomConfetti {
    package static let palette: [UInt32] = [0xFF3B30, 0xFF9500, 0xFFCC00, 0x34C759, 0x007AFF, 0xAF52DE, 0xFF2D55, 0x5AC8FA]

    package private(set) var pieces: [LoomConfettiPiece] = []
    private let limit: Int
    private var room = 0

    package init(limit: Int) {
        self.limit = limit
    }

    package var count: Int { pieces.count }

    package var instances: [LoomConfettiInstance] { pieces.map(LoomConfettiInstance.init) }

    package func spawn(_ count: Int, colors: [UInt32], random: () -> Float, _ place: (Int) -> (x: Float, y: Float, vx: Float, vy: Float)) {
        let count = min(count, limit - pieces.count)
        guard count > 0 else { return }
        if pieces.count + count > room {
            room = max(pieces.count + count, room * 2, 64)
            for i in pieces.indices { pieces[i].life = 0 }
        }
        let palette = colors.isEmpty ? Self.palette : colors
        for number in 0..<count { pieces.append(LoomConfettiPiece(at: place(number), palette: palette, random: random)) }
    }

    package func step(_ dt: Float, gravity: SIMD2<Float>, floor: Float?) {
        let damp = 1 / (1 + 2.6 * dt)
        var live: [LoomConfettiPiece] = [], i = 0
        swap(&live, &pieces)
        while i < live.count {
            live[i].life -= dt
            if live[i].life <= 0 {
                live.swapAt(i, live.count - 1)
                live.removeLast()
                continue
            }
            Self.advance(&live[i], dt, damp, gravity, floor)
            i += 1
        }
        swap(&live, &pieces)
    }

    package func clear() { pieces.removeAll(keepingCapacity: true) }

    private static func advance(_ piece: inout LoomConfettiPiece, _ dt: Float, _ damp: Float, _ gravity: SIMD2<Float>, _ floor: Float?) {
        piece.phase += piece.flipSpeed * dt
        let sway = sin(piece.phase * 0.5) * 120
        piece.velocity.x = (piece.velocity.x + gravity.x * dt) * damp + sway * dt
        piece.velocity.y = (piece.velocity.y + gravity.y * dt) * damp
        piece.position.x += piece.velocity.x * dt
        piece.position.y += piece.velocity.y * dt
        piece.angle += piece.spin * dt
        guard let floor, piece.position.y > floor - piece.halfSize.y else { return }
        piece.position.y = floor - piece.halfSize.y
        piece.velocity.y = -abs(piece.velocity.y) * 0.15
        piece.velocity.x *= 0.5
        piece.spin *= 0.5
        piece.flipSpeed *= 0.6
    }
}
