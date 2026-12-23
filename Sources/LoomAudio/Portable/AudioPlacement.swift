import Foundation
import LoomSIMD
import LoomUI

struct LoomAudioPlacement: Equatable {
    let pan: Float
    let attenuation: Float

    init(pan: Float, offset: SIMD3<Float>?, range: Float, rolloff: Float) {
        guard let offset, range > 0 else {
            self.pan = pan
            attenuation = 1
            return
        }
        self.pan = clamp(pan + offset.x / (range * 0.5), -1, 1)
        let distance = simd_length(SIMD2(offset.x, offset.y))
        let nearness = clamp(1 - distance / range, 0, 1)
        let smoothed = nearness * nearness * (3 - 2 * nearness)
        attenuation = rolloff != 1 && rolloff > 0 ? pow(smoothed, rolloff) : smoothed
    }

    func point(around listener: SIMD3<Float>, forward: SIMD3<Float>, up: SIMD3<Float>) -> SIMD3<Float> {
        let right = simd_normalize(simd_cross(forward, up))
        let angle = pan * .pi / 2
        return listener + right * sin(angle) + simd_normalize(forward) * cos(angle)
    }
}

struct LoomAudioDistance: Equatable {
    static let reference: Float = 1
    let maximum: Float
    let rolloff: Float

    init(range: Float = 0, rolloff: Float = 1) {
        maximum = range > 0 ? range : 60
        self.rolloff = max(0, rolloff)
    }

    func gain(at distance: Float) -> Float {
        let reach = min(max(distance, Self.reference), max(Self.reference, maximum))
        return Self.reference / (Self.reference + rolloff * (reach - Self.reference))
    }
}

extension LoomAudioListener {
    static let resting = LoomAudioListener(position: .zero, forward: SIMD3(0, 0, -1), up: SIMD3(0, 1, 0))
}

@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
