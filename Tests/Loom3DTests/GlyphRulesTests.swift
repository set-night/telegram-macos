@testable import Loom3D
import LoomCore
import simd
import XCTest

final class GlyphRulesTests: XCTestCase {
    func testAPuffStartsAroundItsPointAndShrinks() {
        let dust = DustPuffs3D()
        var cards: [GrassCard] = []
        dust.cards(at: 0, into: &cards)
        XCTAssertTrue(cards.isEmpty)
        dust.spawn(at: F3(1, 2, 3), color: 0xFF12_3456, time: 10)
        dust.cards(at: 10, into: &cards)
        XCTAssertEqual(cards.count, DustPuffs3D.perPuff)
        for (card, p) in zip(cards, dust.particles) {
            XCTAssertEqual(card.height, p.size)
            XCTAssertEqual(card.color, 0xFF12_3456)
            XCTAssertEqual(simd_length(SIMD2<Float>(card.x - 1, card.z - 3)), 0.06, accuracy: 1e-5)
            XCTAssertEqual(card.y, 2 - p.size * 0.3, accuracy: 1e-5)
        }
        let sizes = cards.map(\.height)
        dust.cards(at: 10.3, into: &cards)
        XCTAssertEqual(cards.count, sizes.count)
        XCTAssertTrue(zip(cards, sizes).allSatisfy { $0.height < $1 })
        XCTAssertTrue(cards.allSatisfy { simd_length(SIMD2<Float>($0.x - 1, $0.z - 3)) > 0.06 })
        XCTAssertTrue(dust.alive(at: dust.lastDeath - 0.001))
        XCTAssertFalse(dust.alive(at: dust.lastDeath))
    }

    func testOldPuffsMakeRoomForNewOnes() {
        let dust = DustPuffs3D(), puffs = DustPuffs3D.capacity / DustPuffs3D.perPuff
        for time in 0 ... puffs { dust.spawn(at: .zero, color: 0, time: Double(time)) }
        XCTAssertEqual(dust.particles.count, DustPuffs3D.capacity)
        XCTAssertEqual(dust.particles.prefix(DustPuffs3D.perPuff).map(\.born), [Double](repeating: Double(puffs), count: DustPuffs3D.perPuff))
        XCTAssertEqual(dust.particles[DustPuffs3D.perPuff].born, 1)
    }

    func testMeshFiltersIgnoreCaseAndNeedAWholeName() throws {
        let filter = try XCTUnwrap(MeshFilter3D(.record(["hide": .list([.string("Body.*"), .string("hat")])])))
        XCTAssertEqual(["body", "BODY.leg", "bodywork", "Hat", "hat.pin"].map(filter.hides), [true, true, false, true, false])
        XCTAssertTrue(try XCTUnwrap(MeshFilter3D(.record(["hide": .string("*")]))).hides("anything"))
        XCTAssertNil(MeshFilter3D(.record(["hide": .list([.string("")])])))
        XCTAssertNil(MeshFilter3D(.string("body")))
    }
}
