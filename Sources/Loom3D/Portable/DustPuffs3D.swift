import Foundation
import LoomSIMD

struct GrassCard {
    var x: Float
    var y: Float
    var z: Float
    var height: Float
    var color: UInt32
    var glyph: UInt32
}

final class DustPuffs3D {
    struct Particle {
        var origin: F3
        var velocity: F3
        var born: Double
        var life: Float
        var size: Float
        var glyph: UInt8
        var color: UInt32
    }

    static let capacity = 384
    static let perPuff = 6
    static let glyphs = Array(".:'o*~".utf8)
    private(set) var particles: [Particle] = []
    private var next = 0
    private var spawned: UInt32 = 0
    private(set) var lastDeath: Double = -1

    func spawn(at point: F3, color: UInt32, time: Double) {
        for k in 0..<Self.perPuff {
            spawned &+= 1
            var h = spawned &* 0x9E37_79B9
            h ^= h >> 15; h = h &* 0x2C1B_3C6D; h ^= h >> 12
            func unit(_ shift: UInt32) -> Float { Float((h >> shift) & 0xFF) / 255 }
            let angle = (Float(k) + unit(0) * 0.8) * (2 * .pi / Float(Self.perPuff))
            let speed = 0.35 + unit(8) * 0.35
            let p = Particle(origin: point + F3(cos(angle), 0, sin(angle)) * 0.06,
                             velocity: F3(cos(angle) * speed, 0.45 + unit(16) * 0.35, sin(angle) * speed),
                             born: time, life: 0.45 + unit(24) * 0.3, size: 0.13 + unit(4) * 0.08,
                             glyph: Self.glyphs[Int(h % UInt32(Self.glyphs.count))], color: color)
            if particles.count < Self.capacity {
                particles.append(p)
            } else {
                particles[next] = p
                next = (next + 1) % Self.capacity
            }
            lastDeath = max(lastDeath, time + Double(p.life))
        }
    }

    func alive(at time: Double) -> Bool { !particles.isEmpty && time < lastDeath }

    func cards(at time: Double, into out: inout [GrassCard]) {
        out.removeAll(keepingCapacity: true)
        guard alive(at: time) else { return }
        for p in particles {
            let t = Float(time - p.born)
            guard t >= 0, t < p.life else { continue }
            let k = t / p.life
            let size = p.size * (1 - k * k)
            guard size > 0.015 else { continue }
            let spread = (1 - exp(-3 * t)) / 3
            let pos = p.origin + F3(p.velocity.x * spread, p.velocity.y * t - 0.9 * t * t, p.velocity.z * spread)
            out.append(GrassCard(x: pos.x, y: max(p.origin.y, pos.y) - size * 0.3, z: pos.z, height: size, color: p.color, glyph: UInt32(p.glyph)))
        }
    }
}
