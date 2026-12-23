import LockdownParticles
import XCTest

final class ConfirmationParticlesTests: XCTestCase {
    func testFramesStayBoundedAcrossEdgeInputsAndTheRingWraps() {
        let particles = ConfirmationParticles()
        let inputs: [(CGSize, CGFloat, Int)] = [(CGSize(width: 0, height: 0), 0, 1), (CGSize(width: 1, height: 1), 1, 1), (CGSize(width: 46, height: 40), 0.5, 3), (CGSize(width: 10_000, height: 40), 0.999, 100)]
        let frames = (inputs + Array(repeating: (CGSize(width: 300, height: 40), 0.5, 1), count: 500)).map { particles.advance(size: $0.0, progress: $0.1, steps: $0.2) }
        XCTAssertTrue(frames.allSatisfy { $0.count == 242 && $0[121] == ConfirmationParticleValue(0, -100, 0, 0) })
        XCTAssertTrue(frames.allSatisfy { $0.sprites.count == ConfirmationParticles.instanceCount })
        XCTAssertTrue(frames.allSatisfy { $0.sprites.allSatisfy { $0.alpha >= 0 && $0.alpha <= 1 } })
        XCTAssertEqual(frames.prefix(4).map { $0[0].z }, inputs.map { Float($0.1) })
        XCTAssertTrue(frames[503][1...120].allSatisfy { $0.w == 1 })
        XCTAssertEqual(ConfirmationParticles.instanceCount, 11_520)
    }

    func testForwardReversalResizeReducedMotionLargeStepAndCancellation() {
        let particles = ConfirmationParticles()
        let steps: [(width: CGFloat, progress: CGFloat, delta: Double, reduced: Bool, edge: Float, elapsed: Float, emits: Float, restored: Range<Int>)] = [
            (300, 0.8, 0.01, false, 226.2, 0.01, 1, 0..<0), (300, 0.2, 0.01, false, 73.8, 0.01, 1, 152..<212), (300, 0.5, 0.01, false, 150, 0.01, 1, 0..<0),
            (100, 0.5, 0.01, false, 50, 0.01, 1, 182..<242), (300, 0.6, 10, true, 175.4, 0.05, 0, 0..<0), (300, 0, 0.01, false, 0, 0.01, 0, 122..<192),
        ]
        let inputs = steps.map { ConfirmationParticleInput(size: CGSize(width: $0.width, height: 40), progress: $0.progress, delta: $0.delta, reducedMotion: $0.reduced) }
        let frames = inputs.map { particles.advance($0) }
        var time: Float = 0
        for (index, (step, frame)) in zip(steps, frames).enumerated() {
            time += step.elapsed
            XCTAssertEqual(frame[0], ConfirmationParticleValue(step.edge, time, Float(step.progress), step.reduced ? 1 : 0))
            XCTAssertEqual(frame[1 + index], ConfirmationParticleValue(step.edge, time, Float(step.progress), step.emits))
            XCTAssertEqual((122..<242).filter { frame[$0] == ConfirmationParticleValue(time, 1, 0, 0) }, Array(step.restored))
            XCTAssertEqual(frame.sprites.count, 11_520)
            XCTAssertTrue(frame.sprites.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.radius.isFinite && $0.alpha.isFinite && $0.shade.isFinite })
            XCTAssertTrue(frame.sprites.allSatisfy { $0.alpha >= 0 && $0.alpha <= 1 })
            XCTAssertEqual(frame.spriteBuffer.count, frame.sprites.count * 8)
            for index in frame.sprites.indices {
                XCTAssertEqual(frame.spriteBuffer[index * 8], frame.sprites[index].x)
                XCTAssertEqual(frame.spriteBuffer[index * 8 + 1], frame.sprites[index].y)
                XCTAssertEqual(frame.spriteBuffer[index * 8 + 2], frame.sprites[index].radius)
                XCTAssertEqual(frame.spriteBuffer[index * 8 + 3], frame.sprites[index].alpha)
                XCTAssertEqual(frame.spriteBuffer[index * 8 + 4], frame.sprites[index].shade)
            }
        }

        let forward = frames[0].sprites
        XCTAssertGreaterThan(forward[0..<7680].filter { $0.alpha > 0 }.count, 0)
        XCTAssertEqual(forward[7680...].filter { $0.alpha > 0 }.count, 0)

        let reversed = frames[1].sprites
        XCTAssertGreaterThan(reversed[7680...].filter { $0.alpha > 0 }.count, 0)
        let restoredColumns = (0..<120).filter { column in
            reversed[(7680 + column * 32)..<(7680 + (column + 1) * 32)].contains { $0.alpha > 0 }
        }
        XCTAssertEqual(restoredColumns, Array(30..<90))

        XCTAssertNotEqual(frames[2].sprites.map(\.x), frames[3].sprites.map(\.x))
        XCTAssertEqual(frames[3].width, 100)
        XCTAssertGreaterThan(frames[3].sprites[7680...].filter { $0.alpha > 0 }.count, 0)

        XCTAssertTrue(frames[4].sprites.allSatisfy { $0.alpha == 0 })
        XCTAssertEqual(frames[4][0].y - frames[3][0].y, 0.05, accuracy: 0.00001)

        XCTAssertEqual(frames[5][0].z, 0)
        XCTAssertEqual(frames[5][0].x, 0)
        XCTAssertEqual(frames[5][6].w, 0)
        XCTAssertGreaterThan(frames[5].sprites[7680...].filter { $0.alpha > 0 }.count, 0)
    }

    func testRepeatedInputsProduceTheSameSprites() {
        let input = ConfirmationParticleInput(size: CGSize(width: 330, height: 46), progress: 0.45, delta: 1 / 60)
        let first = ConfirmationParticles()
        let second = ConfirmationParticles()
        var left = first.advance(input)
        var right = second.advance(input)
        for progress in [0.5, 0.6, 0.3, 0.0] as [CGFloat] {
            let next = ConfirmationParticleInput(size: input.size, progress: progress, delta: 1 / 60)
            left = first.advance(next)
            right = second.advance(next)
            XCTAssertEqual(left, right)
        }
        XCTAssertEqual(left.sprites.count, ConfirmationParticles.instanceCount)
    }

    func testUniformsPlaceTheTrackInsideItsOverflowAndWrapTheShimmer() {
        func uniforms(time: TimeInterval, canvas: CGSize? = nil) -> ConfirmationParticleUniforms {
            ConfirmationParticleUniforms(size: CGSize(width: 330, height: 46), scale: 2, time: time, color: (0.25, 0.5, 0.75), caption: CGRect(origin: CGPoint(x: 40, y: 12), size: CGSize(width: 250, height: 22)), canvas: canvas, origin: CGPoint(x: 0, y: 24))
        }
        let track = uniforms(time: 0.5)
        XCTAssertEqual(track.color, ConfirmationParticleValue(0.25, 0.5, 0.75, 1))
        XCTAssertEqual(track.view, ConfirmationParticleValue(330, 94, 2, 0.5))
        XCTAssertEqual(track.caption, ConfirmationParticleValue(40, 12, 250, 22))
        XCTAssertEqual(track.track, ConfirmationParticleValue(0, 24, 330, 46))
        XCTAssertEqual(uniforms(time: 1.6 * 100_000 + 0.5).view.w, 0.5, accuracy: 0.0001)
        XCTAssertEqual(uniforms(time: 0, canvas: CGSize(width: 370, height: 420)).view, ConfirmationParticleValue(370, 420, 2, 0))
    }
}
