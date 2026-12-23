@testable import Loom3D
import LoomCore
import LoomSIMD
import XCTest

final class GlyphRulesTests: XCTestCase {
    func testLevelsShrinkToOnePixel() {
        let sizes = GlyphLevels3D.sizes(width: 40, height: 64)
        XCTAssertEqual(sizes.map(\.width), [40, 20, 10, 5, 2, 1, 1])
        XCTAssertEqual(sizes.map(\.height), [64, 32, 16, 8, 4, 2, 1])
        XCTAssertEqual(GlyphLevels3D.sizes(width: 1, height: 1).count, 1)
        let levels = GlyphLevels3D.all(width: 40, height: 64, pixels: [UInt8](repeating: 9, count: 40 * 64))
        XCTAssertEqual(levels.map(\.width), sizes.map(\.width))
        XCTAssertEqual(levels.map(\.height), sizes.map(\.height))
        XCTAssertTrue(levels.allSatisfy { $0.pixels == [UInt8](repeating: 9, count: $0.width * $0.height) })
    }

    func testALevelAveragesFourPixels() {
        let levels = GlyphLevels3D.all(width: 3, height: 2, pixels: [10, 20, 200, 30, 41, 250])
        XCTAssertEqual(levels, [.init(width: 3, height: 2, pixels: [10, 20, 200, 30, 41, 250]), .init(width: 1, height: 1, pixels: [25])])
        XCTAssertEqual(GlyphLevels3D.all(width: 1, height: 4, pixels: [0, 3, 8, 8]).map(\.pixels), [[0, 3, 8, 8], [2, 8], [5]])
    }

    func testAPuffRisesFromItsPointAndFades() throws {
        let dust = DustPuffs3D(), point = F3(1, 2, 3)
        var cards: [GrassCard] = []
        dust.cards(at: 0, into: &cards)
        XCTAssertTrue(cards.isEmpty)
        dust.spawn(at: point, color: 0xFF12_3456, time: 10)
        dust.cards(at: 10, into: &cards)
        XCTAssertEqual(cards.count, DustPuffs3D.perPuff)
        for (card, p) in zip(cards, dust.particles) {
            XCTAssertEqual(card.height, p.size)
            XCTAssertEqual(card.color, 0xFF12_3456)
            XCTAssertEqual(simd_length(SIMD2(card.x - 1, card.z - 3)), 0.06, accuracy: 1e-5)
            XCTAssertEqual(card.y, 2 - p.size * 0.3, accuracy: 1e-5)
        }
        let sizes = cards.map(\.height)
        dust.cards(at: 10.3, into: &cards)
        XCTAssertTrue(zip(cards, sizes).allSatisfy { $0.height < $1 })
        XCTAssertTrue(cards.allSatisfy { simd_length(SIMD2($0.x - 1, $0.z - 3)) > 0.06 })
        XCTAssertTrue(dust.alive(at: dust.lastDeath - 0.001))
        XCTAssertFalse(dust.alive(at: dust.lastDeath))
        dust.cards(at: dust.lastDeath, into: &cards)
        XCTAssertTrue(cards.isEmpty)
    }

    func testOldPuffsMakeRoomForNewOnes() {
        let dust = DustPuffs3D(), puffs = DustPuffs3D.capacity / DustPuffs3D.perPuff
        for time in 0 ... puffs { dust.spawn(at: .zero, color: 0, time: Double(time)) }
        XCTAssertEqual(dust.particles.count, DustPuffs3D.capacity)
        XCTAssertEqual(dust.particles.prefix(DustPuffs3D.perPuff).map(\.born), [Double](repeating: Double(puffs), count: DustPuffs3D.perPuff))
        XCTAssertEqual(dust.particles[DustPuffs3D.perPuff].born, 1)
    }

    func testMeshFiltersHideByNameAndPrefix() throws {
        let filter = try XCTUnwrap(MeshFilter3D(.record(["hide": .list([.string("Body.*"), .string("hat")]), "show": .string("body.arm")])))
        XCTAssertEqual(["body", "BODY.leg", "body.arm", "bodywork", "Hat", "hat.pin"].map(filter.hides), [true, true, false, false, true, false])
        XCTAssertTrue(try XCTUnwrap(MeshFilter3D(.record(["hide": .string("*")]))).hides("anything"))
        XCTAssertNil(MeshFilter3D(.record(["hide": .list([.string("")])])))
        XCTAssertNil(MeshFilter3D(.string("body")))
    }
}
