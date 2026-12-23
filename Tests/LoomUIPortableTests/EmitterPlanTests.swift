import LoomCompiler
import LoomCore
@testable import LoomUI
import XCTest

final class EmitterPlanTests: XCTestCase {
    private final class Measurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { .zero }
        func imageSize(_ element: Element) -> CGSize { .zero }
    }

    private let app = LoomLimits.of(.app), untrusted = LoomLimits.of(.untrusted)

    private func kind(_ source: String, bounded: Bool = false) throws -> LoomEmitterKind? {
        let session = LoomLayoutSession(document: try LoomCompiler.compile("ZStack { \(source).id(\"fx\") }"), measurer: Measurer(), trust: .app)
        _ = session.layout(in: CGSize(width: 100, height: 100))
        var match: Element?
        session.runtime.root.forEachDescendant { if $0.style.id == "fx" { match = $0 } }
        let element = try XCTUnwrap(match)
        return LoomEmitterKind(LoomParticleOptions(element), of: element, bounded: bounded)
    }

    private func cell(_ rate: Double, _ lifetime: Double, _ range: Double = 0) -> LoomParticleCell {
        var cell = LoomParticleCell()
        (cell.birthRate, cell.lifetime, cell.lifetimeRange) = (rate, lifetime, range)
        return cell
    }

    func testWhichEmitterAViewNeeds() throws {
        XCTAssertNil(try kind("Rect()"))
        XCTAssertEqual(try kind("Rect().particles(birthRate: 1)"), .cells)
        XCTAssertEqual(try kind("Particles()"), .cells)
        XCTAssertEqual(try kind(#"Rect().particles(style: "spoiler")"#), .movingDust)
        XCTAssertEqual(try kind(#"Rect().particles(style: "spoiler", stationary: true)"#), .stationaryDust)
        XCTAssertEqual(try kind("Rect().particles(stationary: true)"), .cells)
        XCTAssertEqual(try kind(#"Rect().particles(engine: "spritekit")"#), .cells)
    }

    func testAnEffectWithABudgetNeverUsesSpriteKit() throws {
        XCTAssertNil(try kind(#"Particles("fire.sks")"#))
        XCTAssertNil(try kind(#"Particles(engine: "spritekit")"#))
        XCTAssertEqual(try kind(#"Particles("fire.sks")"#, bounded: true), .cells)
    }

    func testALifetimeEndsAtTheLimitOfTheTrust() {
        let long = [cell(1, 1000, 1000)]
        XCTAssertEqual(LoomEmitterRun(long, duration: 1000, limits: app, budget: nil).cells, [.init(birthRate: 1, lifetime: 600, lifetimeRange: 1000)])
        XCTAssertEqual(LoomEmitterRun(long, duration: 1000, limits: app, budget: nil).seconds, 600)
        let short = LoomEmitterRun(long, duration: 1000, limits: untrusted, budget: nil)
        XCTAssertEqual(short.cells, [.init(birthRate: 1, lifetime: 10, lifetimeRange: 1000)])
        XCTAssertEqual(short.seconds, 10)
        XCTAssertNil(LoomEmitterRun(long, duration: nil, limits: app, budget: nil).seconds)
        XCTAssertEqual(LoomEmitterRun(long, duration: 2, limits: app, budget: nil).seconds, 2)
    }

    func testABudgetShortensEveryParticleAndTheBurst() {
        let run = LoomEmitterRun([cell(1, 1.5, 3), cell(1, 9, 9), cell(1, -1, -1)], duration: nil, limits: app, budget: .plugin)
        XCTAssertEqual(run.cells.map(\.lifetime), [1.5, 2, 0])
        XCTAssertEqual(run.cells.map(\.lifetimeRange), [0.5, 0, 0])
        XCTAssertEqual(run.seconds, 0.5)
        XCTAssertEqual(LoomEmitterRun([cell(1, 1)], duration: 0.25, limits: app, budget: .plugin).seconds, 0.25)
        XCTAssertEqual(LoomEmitterRun([cell(1, 1)], duration: 8, limits: app, budget: .plugin).seconds, 0.5)
    }

    func testAllCellsShareTheParticleLimit() {
        let endless = LoomEmitterRun([cell(1000, 5.9), cell(10, 1000)], duration: nil, limits: untrusted, budget: nil).cells
        XCTAssertEqual(endless[0].birthRate, 50, accuracy: 0.001)
        XCTAssertEqual(endless[1].birthRate, 0.5, accuracy: 0.001)
        XCTAssertEqual(LoomEmitterRun([cell(1000, 0.3)], duration: nil, limits: untrusted, budget: nil).cells[0].birthRate, 1000)
        XCTAssertEqual(LoomEmitterRun([cell(1000, 5)], duration: 1, limits: app, budget: nil).cells[0].birthRate, 1000)
        XCTAssertEqual(LoomEmitterRun([cell(10000, 5)], duration: 1, limits: app, budget: nil).cells[0].birthRate, 5000)
        XCTAssertEqual(LoomEmitterRun([cell(1200, 1)], duration: nil, limits: app, budget: .plugin).cells[0].birthRate, 600)
    }

    func testABurstStartsOnlyWhilePlaying() {
        func birth(_ playing: Bool, _ seconds: Double?) -> [Double?] {
            let birth = LoomEmitterRun.birth(playing: playing, seconds: seconds)
            return [Double(birth.rate), birth.burst]
        }
        XCTAssertEqual(birth(true, nil), [1, nil])
        XCTAssertEqual(birth(true, 0.5), [0, 0.5])
        XCTAssertEqual(birth(true, 0.001), [0, 0.02])
        XCTAssertEqual(birth(false, nil), [0, nil])
        XCTAssertEqual(birth(false, 0.5), [0, nil])
    }

    func testATransparentKeyframeKeepsItsAlphaAndTime() {
        let frames = [LoomParticleColorKeyframe(time: 0, red: 0, green: 0, blue: 0, alpha: 0), LoomParticleColorKeyframe(time: 0.5, red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4)]
        XCTAssertEqual(LoomParticleColorKeyframe.borrowingColors(frames), [LoomParticleColorKeyframe(time: 0, red: 0.1, green: 0.2, blue: 0.3, alpha: 0), frames[1]])
    }

    func testTheFallbackRampStartsAtThePeak() throws {
        func frame(_ time: CGFloat, _ value: CGFloat, _ alpha: CGFloat) -> LoomParticleColorKeyframe {
            LoomParticleColorKeyframe(time: time, red: value, green: value / 2, blue: 1 - value, alpha: alpha)
        }
        XCTAssertNil(LoomParticleColorKeyframe.ramp([]))
        let falling = try XCTUnwrap(LoomParticleColorKeyframe.ramp([frame(0, 0, 0), frame(0.5, 1, 1), frame(1, 0, 0.5)]))
        XCTAssertEqual(falling.first, frame(0.5, 1, 1))
        XCTAssertEqual(falling.last, frame(1, 0, 0.5))
        let speeds = try XCTUnwrap(falling.first.speeds(to: falling.last, lifetime: 4))
        XCTAssertEqual([speeds.red, speeds.green, speeds.blue, speeds.alpha], [-0.5, -0.25, 0.5, -0.25])
        XCTAssertEqual(try XCTUnwrap(falling.first.speeds(to: falling.last, lifetime: 0)).red, -200, accuracy: 0.01)
        XCTAssertNil(falling.last.speeds(to: falling.first, lifetime: 4))
        XCTAssertEqual(LoomParticleColorKeyframe.ramp([frame(0, 0, 0), frame(1, 1, 1)])?.first, frame(0, 0, 0))
    }
}
