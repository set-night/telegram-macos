import Foundation
@testable import LoomCore
import XCTest

final class DustEmitterTests: XCTestCase {
    private typealias Setting = LoomDustEmitter.Setting

    func testASpeckGlowsInTheMiddleOfItsLifeAndGoesOut() {
        XCTAssertEqual([0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1].map(LoomDustEmitter.glow), [0, 0, 0, 0.5, 1, 0.5, 0, -0.5, -1])
        XCTAssertEqual([-3, 4, .infinity].map(LoomDustEmitter.glow), [0, -1, -1])
        XCTAssertEqual(LoomDustEmitter.speckSide, 10.0 / 9, accuracy: 1e-12)
    }

    func testBirthsFollowTheAreaUpToTheBudget() {
        XCTAssertEqual(LoomDustEmitter.births(area: 1000.0, density: LoomTextDust.density), 350)
        XCTAssertEqual(LoomDustEmitter.births(area: Float(1e9), density: LoomTextDust.density), 100_000)
        XCTAssertEqual(LoomDustEmitter.births(area: 1000.0, density: 0.35, most: 20), 20)
        XCTAssertEqual(LoomMediaDust.births(area: 10_000.0, .moving, particles: nil), 200)
        XCTAssertEqual(LoomMediaDust.births(area: 10_000.0, .stationary, particles: nil), 160)
        XCTAssertEqual(LoomMediaDust.births(area: Float(10_000), .moving, particles: 300), 37.5)
        XCTAssertEqual(LoomMediaDust.births(area: Float(281 * 200), .moving, particles: nil), Float(281 * 200) * 0.02)
    }

    func testHiddenTextIsCoveredInsideItsLine() {
        XCTAssertEqual(LoomTextDust.word(CGRect(x: 10, y: 20, width: 80, height: 16)), CGRect(x: 12, y: 22, width: 76, height: 12))
        XCTAssertNil(LoomTextDust.word(CGRect(x: 0, y: 0, width: 3, height: 16)))
        XCTAssertEqual(LoomTextDust.hideDuration, 0.2)
        XCTAssertEqual(LoomTextDust.revealDuration, 0.2)
    }

    func testTextDustLivesOneSecondAndWaitsForAFinger() {
        let dust = LoomTextDust.emitter
        XCTAssertEqual([dust.lifetime, dust.speedRange, dust.mass, dust.massRange], [1, 20, 3, 2])
        XCTAssertEqual(dust.shape, "rectangles")
        XCTAssertEqual(dust.behaviors.map(\.type), ["simpleAttractor", "valueOverLife"])
        XCTAssertEqual(dust.behaviors[0].settings, [Setting("name", .text("fingerAttractor"))])
        XCTAssertEqual(dust.behaviors[1].settings, [Setting("keyPath", .text("color.alpha")), Setting("values", .numbers([0, 0, 1, 0, -1])), Setting("additive", .flag(true))])
        XCTAssertEqual(dust.tuning, [Setting("fingerAttractor.stiffness", .number(4)), Setting("fingerAttractor.enabled", .flag(false))])
        let pull = LoomDustEmitter.pull(CGSize(width: 160, height: 120))
        XCTAssertEqual(pull.radius, 160)
        XCTAssertEqual(pull.falloff, -80)
        XCTAssertEqual(LoomDustEmitter.pull(CGSize(width: 10, height: 30)).radius, 30)
    }

    func testOnlyMovingMediaDustHasAttractors() throws {
        let still = LoomMediaDust.emitter(.stationary), moving = LoomMediaDust.emitter(.moving)
        XCTAssertEqual([still.lifetime, still.speedRange, still.mass, still.massRange], [8, 0, 1, 0.01])
        XCTAssertEqual(still.shape, "rectangle")
        XCTAssertEqual(still.behaviors.map(\.type), ["valueOverLife", "valueOverLife"])
        XCTAssertEqual(still.tuning, [])
        XCTAssertEqual(moving.behaviors.suffix(2), still.behaviors[...])
        XCTAssertEqual(moving.behaviors.map(\.type), ["simpleAttractor", "simpleAttractor", "simpleAttractor", "valueOverLife", "valueOverLife"])
        XCTAssertEqual(moving.behaviors[1].settings, [Setting("name", .text("randomAttractor1")), Setting("falloff", .whole(20)), Setting("radius", .whole(35)), Setting("stiffness", .whole(5)), Setting("position", .point(.zero))])
        XCTAssertEqual(moving.behaviors[2], LoomTextDust.emitter.behaviors[0])
        XCTAssertEqual(moving.tuning, LoomTextDust.emitter.tuning)
        XCTAssertEqual(still.behaviors[0].settings[1].amount, .numbers((0..<8).flatMap { _ in [0, 0, 1, 0, -1] }))
        XCTAssertEqual(still.behaviors[1].settings, [Setting("keyPath", .text("scale")), Setting("values", .numbers([0, 0.5])), Setting("locations", .numbers([0, 0.05]))])
    }

    func testMovingDustReachesBeyondTheMediaAndStartsToWanderOnce() throws {
        let bounds = CGRect(x: 0, y: 0, width: 120, height: 80)
        var moving = LoomMediaDustState(mode: .moving), still = LoomMediaDustState(mode: .stationary)
        XCTAssertEqual(moving.layout(in: .zero, from: .zero, particles: nil)?.startsWandering, true)
        moving = LoomMediaDustState(mode: .moving)
        let first = try XCTUnwrap(moving.layout(in: bounds, from: .zero, particles: nil))
        XCTAssertEqual(first.frame, CGRect(x: -20, y: -20, width: 160, height: 120))
        XCTAssertEqual(first.births, 384, accuracy: 0.01)
        XCTAssertTrue(first.startsWandering)
        XCTAssertNil(moving.layout(in: bounds, from: first.frame, particles: nil))
        XCTAssertEqual(moving.layout(in: CGRect(x: 0, y: 0, width: 200, height: 80), from: first.frame, particles: nil)?.startsWandering, false)
        let quiet = try XCTUnwrap(still.layout(in: bounds, from: .zero, particles: 300))
        XCTAssertEqual(quiet, .init(frame: bounds, births: 37.5, startsWandering: false))
    }

    func testTwoAttractorsWanderThroughMovingDust() {
        XCTAssertEqual(LoomDustWander.paths, [LoomDustWander(attractor: "randomAttractor0", margin: 0.2), LoomDustWander(attractor: "randomAttractor1", margin: 0.1)])
        XCTAssertEqual(LoomDustWander.duration, 3)
        XCTAssertEqual([LoomDustWander.falloff.from, LoomDustWander.falloff.to, LoomDustWander.falloff.duration], [-20, 60, 2])
    }

    func testHolesFollowTheChildrenAndAreCutOnlyWhenTheyChange() {
        var dust = LoomMediaDustState(mode: .moving)
        let size = CGSize(width: 160, height: 120)
        let pill = (CGRect(x: 10, y: 20, width: 60, height: 30), CGFloat(40)), nothing = (CGRect(x: 0, y: 0, width: 0, height: 9), CGFloat(2))
        XCTAssertEqual(dust.cut([], in: size), [])
        XCTAssertEqual(dust.cut([pill, nothing], in: size), [.init(rect: CGRect(x: 30, y: 40, width: 60, height: 30), radius: 15)])
        XCTAssertNil(dust.cut([pill], in: size))
        XCTAssertEqual(dust.cut([(pill.0, 4)], in: size)?.map(\.radius), [4])
        XCTAssertNotNil(dust.cut([(pill.0, 4)], in: CGSize(width: 161, height: 120)))
        _ = dust.layout(in: CGRect(x: 0, y: 0, width: 50, height: 50), from: .zero, particles: nil)
        XCTAssertNotNil(dust.cut([(pill.0, 4)], in: CGSize(width: 161, height: 120)))
    }
}
