import LoomGame
import XCTest

final class ConfettiTests: XCTestCase {
    private final class Dice {
        private var values: [Float]
        private(set) var used = 0

        init(_ values: [Float]) { self.values = values }

        func roll() -> Float {
            used += 1
            return values[(used - 1) % values.count]
        }
    }

    private func confetti(_ count: Int = 1, limit: Int = 100, colors: [UInt32] = [0x336699], dice: [Float] = [0.5], at place: @escaping (Int) -> (x: Float, y: Float, vx: Float, vy: Float) = { _ in (10, 20, 30, -40) }) -> LoomConfetti {
        let confetti = LoomConfetti(limit: limit), dice = Dice(dice)
        confetti.spawn(count, colors: colors, random: dice.roll, place)
        return confetti
    }

    func testAPieceTakesItsLookFromTheDiceInOrder() throws {
        let dice = Dice([0.25, 0.75, 0.5, 0.1, 0.5, 0.4, 0.25, 0.9])
        let confetti = LoomConfetti(limit: 10)
        confetti.spawn(1, colors: [0x112233, 0xAABBCC], random: dice.roll) { _ in (1, 2, 3, 4) }
        let piece = try XCTUnwrap(confetti.pieces.first)
        XCTAssertEqual(dice.used, 8)
        XCTAssertEqual(piece.position, SIMD2(1, 2))
        XCTAssertEqual(piece.velocity, SIMD2(3, 4))
        XCTAssertEqual(piece.angle, .pi / 2, accuracy: 1e-6)
        XCTAssertEqual(piece.spin, 4, accuracy: 1e-6)
        XCTAssertEqual(piece.phase, .pi, accuracy: 1e-6)
        XCTAssertEqual(piece.flipSpeed, 7, accuracy: 1e-6)
        XCTAssertEqual(piece.life, 3.2, accuracy: 1e-6)
        XCTAssertFalse(piece.isRound)
        XCTAssertEqual(piece.halfSize.x, 5 * 0.35, accuracy: 1e-6)
        XCTAssertEqual(piece.halfSize.y, 5, accuracy: 1e-6)
        XCTAssertEqual(piece.color, 0xFFCC_BBAA)
    }

    func testAThirdOfThePiecesIsRoundAndTheOthersAreWideOrNarrow() {
        func shape(_ kind: Float) -> LoomConfettiPiece { confetti(dice: [0, 0, 0, 0, 0, kind, 0.5, 0]).pieces[0] }
        XCTAssertEqual([shape(0), shape(0.4), shape(0.7), shape(1)].map(\.isRound), [false, false, true, false])
        assertClose([shape(0), shape(0.4), shape(0.7)].flatMap { [$0.halfSize.x, $0.halfSize.y] }, [3.6, 6, 2.1, 6, 3.6, 3])
    }

    func testTheLimitAndTheDefaultColorsHold() {
        let confetti = confetti(8, limit: 5, colors: [], dice: [0.999])
        XCTAssertEqual(confetti.count, 5)
        XCTAssertEqual(confetti.pieces[0].color, 0xFFFA_C85A)
        confetti.spawn(3, colors: [], random: { 0 }) { _ in (0, 0, 0, 0) }
        XCTAssertEqual(confetti.count, 5)
        confetti.clear()
        XCTAssertEqual(confetti.count, 0)
        confetti.spawn(3, colors: [], random: { 0 }) { number in (Float(number), 0, 0, 0) }
        XCTAssertEqual(confetti.pieces.map(\.position.x), [0, 1, 2])
        XCTAssertEqual(confetti.pieces[0].color, 0xFF30_3BFF)
    }

    func testAStepAppliesGravityDragSwayAndSpin() {
        let confetti = confetti(dice: [0.25, 0.75, 0.25, 0.4, 0.5, 0, 0.5, 0])
        confetti.step(0.1, gravity: SIMD2(5, 100), floor: nil)
        let piece = confetti.pieces[0], damp: Float = 1 / 1.26, phase = Float.pi / 2 + 1
        let vx = (30 + 0.5) * damp + sin(phase * 0.5) * 12, vy: Float = (-40 + 10) * damp
        XCTAssertEqual(piece.phase, phase, accuracy: 1e-5)
        XCTAssertEqual(piece.velocity.x, vx, accuracy: 1e-4)
        XCTAssertEqual(piece.velocity.y, vy, accuracy: 1e-4)
        XCTAssertEqual(piece.position.x, 10 + vx * 0.1, accuracy: 1e-4)
        XCTAssertEqual(piece.position.y, 20 + vy * 0.1, accuracy: 1e-4)
        XCTAssertEqual(piece.angle, .pi / 2 + 0.4, accuracy: 1e-5)
        XCTAssertEqual(piece.life, 3.1, accuracy: 1e-5)
    }

    func testAPieceBouncesOnTheFloorAndSlowsDown() {
        let flying = confetti(dice: [0.25, 0.75, 0.25, 0.4, 0.5, 0, 0.5, 0]) { _ in (0, 73, 40, 300) }
        let landing = confetti(dice: [0.25, 0.75, 0.25, 0.4, 0.5, 0, 0.5, 0]) { _ in (0, 73, 40, 300) }
        flying.step(0.1, gravity: .zero, floor: nil)
        landing.step(0.1, gravity: .zero, floor: 100)
        let free = flying.pieces[0], landed = landing.pieces[0]
        XCTAssertGreaterThan(free.position.y, 95)
        XCTAssertLessThan(free.position.y, 100)
        XCTAssertEqual(landed.position.y, 94)
        XCTAssertEqual(landed.velocity.y, -free.velocity.y * 0.15, accuracy: 1e-4)
        XCTAssertEqual(landed.velocity.x, free.velocity.x * 0.5, accuracy: 1e-4)
        XCTAssertEqual(landed.spin, 2, accuracy: 1e-5)
        XCTAssertEqual(landed.flipSpeed, 6, accuracy: 1e-5)
        XCTAssertEqual(landed.position.x, free.position.x)
    }

    func testABurstThatNeedsMoreRoomEndsTheEarlierPieces() {
        let confetti = LoomConfetti(limit: 200)
        confetti.spawn(60, colors: [1], random: { 0.5 }) { _ in (0, 0, 0, 0) }
        confetti.spawn(4, colors: [1], random: { 0.5 }) { _ in (0, 0, 0, 0) }
        confetti.step(0.1, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.count, 64)
        confetti.spawn(1, colors: [1], random: { 0.5 }) { _ in (0, 0, 0, 0) }
        XCTAssertEqual(confetti.count, 65)
        XCTAssertEqual(confetti.instances[0].color, 0)
        confetti.step(0.1, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.count, 1)
        confetti.spawn(127, colors: [1], random: { 0.5 }) { _ in (0, 0, 0, 0) }
        confetti.step(0.1, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.count, 128)
        confetti.clear()
        confetti.spawn(128, colors: [1], random: { 0.5 }) { _ in (0, 0, 0, 0) }
        confetti.step(0.1, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.count, 128)
    }

    func testPiecesDisappearWhenTheirLifeEnds() {
        let lives: [Float] = [0.5, 0, 0.5, 0, 0.5]
        let confetti = LoomConfetti(limit: 10)
        for (number, life) in lives.enumerated() {
            let dice = Dice([0, 0.5, 0, 0, life, 0, 0, 0])
            confetti.spawn(1, colors: [1], random: dice.roll) { _ in (Float(number), 0, 0, 0) }
        }
        confetti.step(2.5, gravity: .zero, floor: nil)
        assertClose(confetti.pieces.map(\.life), [0.7, 0.7, 0.7])
        confetti.step(1, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.count, 0)
    }

    func testTheLastPieceTakesThePlaceOfARemovedOne() {
        let confetti = LoomConfetti(limit: 10)
        for (number, life) in ([0, 0.5, 0.5, 0.5] as [Float]).enumerated() {
            let dice = Dice([0, 0.5, 0, 0, life, 0, 0, 0])
            confetti.spawn(1, colors: [UInt32(number)], random: dice.roll) { _ in (0, 0, 0, 0) }
        }
        confetti.step(2.5, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.pieces.map { $0.color >> 16 & 0xFF }, [3, 1, 2])
    }

    func testAnInstanceTurnsFlipsAndFades() {
        let confetti = confetti(dice: [0.25, 0.5, 0.125, 0, 0, 0.7, 0.5, 0])
        let fresh = confetti.instances[0]
        XCTAssertEqual(MemoryLayout<LoomConfettiInstance>.stride, 32)
        XCTAssertEqual([fresh.px, fresh.py], [10, 20])
        XCTAssertEqual(fresh.axx, 0, accuracy: 1e-5)
        XCTAssertEqual(fresh.axy, 3.6, accuracy: 1e-5)
        XCTAssertEqual(fresh.ayx, -3 * cos(Float.pi / 4), accuracy: 1e-5)
        XCTAssertEqual(fresh.ayy, 0, accuracy: 1e-5)
        XCTAssertEqual(fresh.color, 0xFF99_6633)
        XCTAssertEqual(fresh.shape, 1)
        confetti.step(2.25, gravity: .zero, floor: nil)
        XCTAssertEqual(confetti.instances[0].color, 0x3F26_190C)
        XCTAssertEqual(self.confetti(dice: [0]).instances[0].shape, 0)
    }

    func testATileHasTheSizeTurnAndCornersOfThePiece() {
        let round = LoomConfettiTile(confetti(dice: [0.0625, 0.5, 0, 0, 0, 0.7, 0.5, 0]).instances[0])
        XCTAssertEqual(round.center, CGPoint(x: 10, y: 20))
        XCTAssertEqual(round.size.width, 7.2, accuracy: 1e-5)
        XCTAssertEqual(round.size.height, 6, accuracy: 1e-5)
        XCTAssertEqual(round.angle, .pi / 8, accuracy: 1e-5)
        XCTAssertEqual(round.cornerRadius, 3.6, accuracy: 1e-5)
        let edge = LoomConfettiTile(confetti(dice: [0, 0.5, 0.25, 0, 0, 0, 0.5, 0]).instances[0])
        XCTAssertEqual(edge.size.height, 0.5)
        XCTAssertEqual(edge.cornerRadius, 0)
    }

    func testTheColorOfATileLosesItsPremultipliedAlpha() {
        let half = LoomConfettiTile.components(0x8040_2000)
        assertClose([half.red, half.green, half.blue, half.alpha].map { Float($0) }, [0, 0.25, 0.5, 0.5019608])
        let clear = LoomConfettiTile.components(0)
        XCTAssertEqual([clear.red, clear.green, clear.blue, clear.alpha], [0, 0, 0, 0])
    }

    func testTheSurfaceStaysInsideItsMemoryAndItsLimits() throws {
        let small = try XCTUnwrap(LoomConfettiSurface(size: CGSize(width: 300.3, height: 200.4), scale: 2))
        XCTAssertEqual(small.scale, 2)
        XCTAssertEqual(small.drawable, CGSize(width: 600, height: 400))
        let large = try XCTUnwrap(LoomConfettiSurface(size: CGSize(width: 2000, height: 1000), scale: 2))
        XCTAssertEqual(Double(large.scale), (Double(24 << 20) / 24_000_000).squareRoot(), accuracy: 1e-9)
        XCTAssertLessThanOrEqual(large.drawable.width * large.drawable.height * 12, CGFloat(24 << 20))
        XCTAssertEqual(LoomConfettiSurface(size: CGSize(width: 16_384, height: 16_384), scale: 2)?.drawable, CGSize(width: 8192, height: 8192))
        for (scale, expected) in [(0.5, 1), (.nan, 1), (.infinity, 1), (20, 8)] as [(CGFloat, CGFloat)] {
            XCTAssertEqual(LoomConfettiSurface(size: CGSize(width: 20, height: 20), scale: scale)?.scale, expected)
        }
        for size in [CGSize(width: 0.5, height: 20), CGSize(width: 20, height: 16_385), CGSize(width: CGFloat.nan, height: 20)] {
            XCTAssertNil(LoomConfettiSurface(size: size, scale: 1))
        }
    }

    private func assertClose(_ a: [Float], _ b: [Float], line: UInt = #line) {
        XCTAssertTrue(a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) <= 1e-5 }, "\(a) is not \(b)", line: line)
    }
}
