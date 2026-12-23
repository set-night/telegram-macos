import LoomCore
import XCTest

final class InfiniteProgressTests: XCTestCase {
    private func ring(_ side: CGFloat, _ lineWidth: CGFloat? = nil, inset: CGFloat = 0) -> LoomProgressRing {
        LoomProgressRing(size: CGSize(width: side, height: side), lineWidth: lineWidth, inset: inset)
    }

    func testTheRingFitsItsBox() {
        XCTAssertEqual([50, 20].map { ring($0).lineWidth }, [2.25, 1.6])
        XCTAssertEqual([ring(50), ring(50, 4), ring(50, 4, inset: 6), ring(50, inset: 1), ring(5)].map(\.radius), [21.375, 23, 20, 20.875, 0])
        XCTAssertNotEqual(ring(50), ring(50, 3))
    }

    func testALongerWayToTheNewProgressTakesLonger() {
        func duration(_ from: CGFloat, _ to: CGFloat) -> Double { LoomProgressFill(from: from, to: to, begin: 0).duration }
        XCTAssertEqual(duration(0, 0.25), 0.2)
        XCTAssertEqual(duration(0.2, 0.55), 0.425, accuracy: 1e-9)
        XCTAssertEqual(duration(0, 1), 0.65, accuracy: 1e-9)
        XCTAssertEqual(duration(1, 0), 0.2)
    }

    func testAnInterruptedFillContinuesFromWhatItShows() {
        let fill = LoomProgressFill(from: 0.2, to: 0.4, begin: 10)
        for (time, end) in [(9.0, 0.2), (10, 0.2), (10.05, 0.2 + 0.2 * 0.12916), (10.1, 0.3), (10.2, 0.4), (11, 0.4)] {
            XCTAssertEqual(Double(fill.end(at: time)), end, accuracy: 1e-5, "\(time)")
        }
    }

    func testAnEndlessRingOpensThenClosesWhileItTurns() {
        for (time, start, end) in [(0, 0, 0), (0.625, 0, 0.25832), (1.25, 0, 1), (1.875, 0.74168, 1), (2.5, 0, 0), (3.75, 0, 1), (-1.25, 0, 1)] as [(Double, Double, Double)] {
            let stroke = LoomEndlessProgress.stroke(at: time)
            XCTAssertEqual(stroke.start, start, accuracy: 1e-5, "\(time)")
            XCTAssertEqual(stroke.end, end, accuracy: 1e-5, "\(time)")
        }
        for (time, turns) in [(0, 0), (0.75, 0.5), (1.5, 0), (2.25, 0.5)] {
            XCTAssertEqual(LoomEndlessProgress.rotation(at: time), .pi + 0.58 + turns * 2 * .pi, accuracy: 1e-6, "\(time)")
        }
    }
}
