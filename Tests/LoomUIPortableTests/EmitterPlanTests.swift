import LoomCompiler
import LoomCore
@testable import LoomUI
import XCTest

final class EmitterPlanTests: XCTestCase {
    private final class Measurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { .zero }
        func imageSize(_ element: Element) -> CGSize { .zero }
    }

    private func kind(_ source: String, bounded: Bool = false) throws -> LoomEmitterKind? {
        let session = LoomLayoutSession(document: try LoomCompiler.compile("ZStack { \(source).id(\"fx\") }"), measurer: Measurer(), trust: .app)
        _ = session.layout(in: CGSize(width: 100, height: 100))
        var match: Element?
        session.runtime.root.forEachDescendant { if $0.style.id == "fx" { match = $0 } }
        let element = try XCTUnwrap(match)
        return LoomEmitterKind(LoomParticleOptions(element), of: element, bounded: bounded)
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

    func testABurstStartsOnlyWhilePlaying() {
        func birth(_ playing: Bool, _ seconds: Double?) -> [Double?] {
            let birth = LoomEmitterBirth(playing: playing, seconds: seconds)
            return [Double(birth.rate), birth.burst]
        }
        XCTAssertEqual(birth(true, nil), [1, nil])
        XCTAssertEqual(birth(true, 0.5), [0, 0.5])
        XCTAssertEqual(birth(true, 0.001), [0, 0.02])
        XCTAssertEqual(birth(false, nil), [0, nil])
        XCTAssertEqual(birth(false, 0.5), [0, nil])
    }
}
