import LoomCompiler
@testable import LoomCore
import XCTest

final class ParticleOptionsTests: XCTestCase {
    private func element(_ source: String) throws -> Element {
        let session = LoomLayoutSession(document: try LoomCompiler.compile("ZStack { \(source).id(\"fx\") }"), measurer: BaselineMeasurer(), trust: .app)
        _ = session.layout(in: CGSize(width: 100, height: 100))
        var match: Element?
        session.runtime.root.forEachDescendant { if $0.style.id == "fx" { match = $0 } }
        return try XCTUnwrap(match)
    }

    private func options(_ arguments: String) throws -> LoomParticleOptions {
        LoomParticleOptions(try element("Particles(\(arguments)).frame(width: 100, height: 50)"))
    }

    private func cells(_ options: LoomParticleOptions) -> [LoomParticleCell] { options.specs.map { options.cell($0) } }

    func testAMissingNumberUsesTheDefault() throws {
        let options = try options("playing: true")
        XCTAssertEqual(cells(options), [LoomParticleCell()])
        XCTAssertTrue(options.isPlaying)
        XCTAssertFalse(options.isSpoiler)
        XCTAssertFalse(options.isStationary)
        XCTAssertFalse(options.isRevealed)
        XCTAssertNil(options.duration)
        XCTAssertEqual([options.shape, options.mode, options.renderMode], ["point", "volume", "unordered"])
        let area = options.area(in: CGSize(width: 200, height: 40))
        XCTAssertEqual(area.center, CGPoint(x: 100, y: 20))
        XCTAssertEqual(area.size, CGSize(width: 200, height: 40))
    }

    func testEveryOptionReachesItsOwnField() throws {
        let options = try options("""
        playing: false, style: "spoiler", stationary: true, revealed: true, shape: "circle", mode: "outline", renderMode: "additive", duration: 3,
        x: 0.25, y: 0.75, width: 0.5, height: 2, birthRate: 1, lifetime: 3, lifetimeRange: 4, velocity: 5, velocityRange: 6, direction: 90, emissionRange: 180,
        spin: 360, spinRange: 45, scale: 7, scaleRange: 8, scaleSpeed: 9, alphaSpeed: 10, alphaRange: 11, colorRange: 12, xAcceleration: 13, yAcceleration: 14, size: 15, image: "star"
        """)
        var cell = LoomParticleCell()
        (cell.birthRate, cell.lifetime, cell.lifetimeRange, cell.velocity, cell.velocityRange) = (1, 3, 4, 5, 6)
        (cell.direction, cell.spread, cell.spin, cell.spinRange) = (.pi / 2, .pi, 2 * .pi, .pi / 4)
        (cell.scale, cell.scaleRange, cell.scaleSpeed) = (7, 8, 9)
        (cell.alphaSpeed, cell.alphaRange, cell.colorRange) = (10, 11, 12)
        (cell.xAcceleration, cell.yAcceleration, cell.size, cell.image) = (13, 14, 15, "star")
        XCTAssertEqual(cells(options), [cell])
        XCTAssertFalse(options.isPlaying)
        XCTAssertTrue(options.isSpoiler)
        XCTAssertTrue(options.isStationary)
        XCTAssertTrue(options.isRevealed)
        XCTAssertEqual(options.duration, 3)
        XCTAssertEqual([options.shape, options.mode, options.renderMode], ["circle", "outline", "additive"])
        let area = options.area(in: CGSize(width: 200, height: 40))
        XCTAssertEqual(area.center, CGPoint(x: 50, y: 30))
        XCTAssertEqual(area.size, CGSize(width: 100, height: 80))
    }

    func testACellInheritsWhatItDoesNotSay() throws {
        let options = try options(#"birthRate: 5, size: 20, image: "dot", color: "red", cells: [["birthRate": 7], ["size": 4, "image": "star", "color": "blue"], ["image": ""]]"#)
        let cells = cells(options)
        XCTAssertEqual(cells.map(\.birthRate), [7, 5, 5])
        XCTAssertEqual(cells.map(\.size), [20, 4, 20])
        XCTAssertEqual(cells.map(\.image), ["dot", "star", ""])
        XCTAssertEqual(options.specs.map { options.color($0) }, [.token("red"), .token("blue"), .token("red")])
        XCTAssertEqual(try self.options("cells: [], birthRate: 3").specs.count, 1)
        XCTAssertNil(try self.options("birthRate: 3").color(.null))
    }

    func testOnlyAParticlesViewUsesItsImageAndSpriteKit() throws {
        let node = LoomParticleOptions(try element(#"Particles("spark", birthRate: 1)"#))
        XCTAssertEqual(cells(node).map(\.image), ["spark"])
        XCTAssertFalse(node.usesSpriteKit)
        XCTAssertTrue(LoomParticleOptions(try element(#"Particles("spark.sks")"#)).usesSpriteKit)
        XCTAssertTrue(try options(#"engine: "spritekit""#).usesSpriteKit)
        XCTAssertFalse(try options(#"engine: "metal""#).usesSpriteKit)
        let modifier = LoomParticleOptions(try element(#"Image("photo.sks").particles(engine: "spritekit", birthRate: 1)"#))
        XCTAssertFalse(modifier.usesSpriteKit)
        XCTAssertEqual(cells(modifier).map(\.image), [""])
    }

    func testOnlyAPositiveDurationEndsTheEmission() throws {
        XCTAssertEqual(try options("duration: 0.5").duration, 0.5)
        XCTAssertNil(try options("duration: 0").duration)
        XCTAssertNil(try options("duration: -1").duration)
        XCTAssertNil(try options(#"duration: "inf""#).duration)
    }

    func testMovingOrPausingKeepsTheSignature() throws {
        let still = try options("birthRate: 3").signature
        XCTAssertEqual(try options("birthRate: 3, playing: false, x: 1, y: 1, width: 0, height: 0").signature, still)
        XCTAssertNotEqual(try options("birthRate: 4").signature, still)
        XCTAssertNotEqual(LoomParticleOptions(try element(#"Particles("spark", birthRate: 3)"#)).signature, still)
        XCTAssertEqual(LoomParticleOptions.unplaced(.int(3)), .int(3))
    }

    func testTheHostChoosesWhichNumbersCount() throws {
        let source = try element(#"Particles(birthRate: "inf", x: "nan", colors: ["red", "blue"], times: ["inf", 1])"#)
        let raw = LoomParticleOptions(source), finite = LoomParticleOptions(source) { $0.asFiniteDouble }
        XCTAssertEqual(cells(raw)[0].birthRate, .infinity)
        XCTAssertEqual(cells(finite)[0].birthRate, 10)
        XCTAssertTrue(raw.area(in: CGSize(width: 10, height: 10)).center.x.isNaN)
        XCTAssertEqual(finite.area(in: CGSize(width: 10, height: 10)).center.x, 5)
        XCTAssertEqual(raw.colorTimes(2), [1, 1])
        XCTAssertEqual(finite.colorTimes(2), [0, 1])
    }

    func testColorTimesNeverRunBackwards() throws {
        let given = try options(#"colors: ["red", "green", "blue"], times: [-1, 0.6, 0.4]"#)
        XCTAssertEqual(given.colors, [.token("red"), .token("green"), .token("blue")])
        XCTAssertEqual(given.colorTimes(3), [0, 0.6, 0.6])
        let spaced = try options(#"colors: ["red", "green", "blue"], times: [0, 5]"#)
        XCTAssertEqual(spaced.colorTimes(3), [0, 0.5, 1])
        XCTAssertEqual(spaced.colorTimes(2), [0, 1])
        XCTAssertEqual(spaced.colorTimes(1), [0])
        XCTAssertEqual(spaced.colorTimes(0), [])
    }

    func testTooManyColorsAreIgnored() throws {
        XCTAssertEqual(try options("colors: range(64)").colors.count, 64)
        XCTAssertEqual(try options("colors: range(65)").colors, [])
        XCTAssertEqual(try options("colors: []").colors, [])
        XCTAssertEqual(try options("birthRate: 1").colors, [])
    }

    func testATransparentColorBorrowsTheNearestVisibleOne() {
        XCTAssertEqual(LoomParticleOptions.colorSources(alphas: [0, 0, 1, 0, 0, 0.5, 0]), [2, 2, 2, 2, 5, 5, 5])
        XCTAssertEqual(LoomParticleOptions.colorSources(alphas: [1, 0, 1]), [0, 0, 2])
        XCTAssertEqual(LoomParticleOptions.colorSources(alphas: [0, 0]), [0, 1])
        XCTAssertEqual(LoomParticleOptions.colorSources(alphas: []), [])
    }

    func testTheRateDropsOnlyAboveTheLimit() {
        func scale(_ seconds: Double?, limit: Double) -> Double? { LoomParticleOptions.throttle(rates: [10, 30], lifetimes: [2, 1], seconds: seconds, limit: limit) }
        XCTAssertNil(scale(nil, limit: 50))
        XCTAssertEqual(scale(nil, limit: 25), 0.5)
        XCTAssertEqual(scale(4, limit: 40), 0.25)
        XCTAssertNil(scale(1, limit: 40))
        XCTAssertEqual(LoomParticleOptions.throttle(rates: [Float(1000)], lifetimes: [0], seconds: nil, limit: 5), 0.5)
    }
}
