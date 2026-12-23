@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ShimmerMaskTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func mask(_ value: Value, _ time: Double, width: Double = 200) throws -> ShimmerMask { try XCTUnwrap(ShimmerMask(value, width: width, at: time)) }

    func testAShimmerMaskSweepsABrightBand() throws {
        let start = try mask("shimmer", 0), half = try mask("shimmer", 0.8)
        for x in [0.0, 100, 200] { XCTAssertEqual(start.alpha(at: x), 0.35, accuracy: 1e-9) }
        XCTAssertEqual(half.middle, 100, accuracy: 1e-3)
        XCTAssertEqual(half.alpha(at: half.middle), 1, accuracy: 1e-9)
        XCTAssertEqual(half.alpha(at: half.middle + 30), 0.675, accuracy: 1e-9)
        XCTAssertEqual(try mask("shimmer", 1.6 + 0.4).middle, try mask("shimmer", 0.4).middle, accuracy: 1e-6)
    }

    func testPendingAndThinkingSweepADimBand() throws {
        let pending = try mask("pending", 0.5), thinking = try mask(["value": "thinking", "period": 2], 1)
        XCTAssertEqual(pending.half, 40)
        XCTAssertEqual(pending.alpha(at: pending.middle), 0.3, accuracy: 1e-9)
        XCTAssertEqual(pending.alpha(at: pending.middle + 50), 1)
        XCTAssertGreaterThan(pending.middle, 100)
        XCTAssertEqual(thinking.half, 100)
        XCTAssertEqual(thinking.middle, 100, accuracy: 1e-3)
        XCTAssertEqual(thinking.alpha(at: thinking.middle), 0.6, accuracy: 1e-9)
        XCTAssertEqual(try mask("pending", 0).middle, -40, accuracy: 1e-9)
        XCTAssertNil(ShimmerMask("circle", width: 200, at: 0))
        XCTAssertNil(ShimmerMask(["path": "M0 0H9V9Z"], width: 200, at: 0))
    }

    func testStripsCoverTheRangeWithoutGaps() throws {
        for time in stride(from: 0.0, to: 1.6, by: 0.1) {
            let strips = try mask("shimmer", time).strips(-50...300) { ($0 * 2).rounded() / 2 }
            XCTAssertEqual(strips.first?.from, -50)
            XCTAssertEqual(strips.last?.to, 300)
            for (a, b) in zip(strips, strips.dropFirst()) {
                XCTAssertEqual(a.to, b.from)
                XCTAssertLessThan(abs(a.alpha - b.alpha), 0.09)
            }
        }
    }

    func testEverythingUnderAShimmerMaskIsDrawnInStrips() throws {
        let screen = try Screen(document: LoomCompiler.compile("ZStack { ZStack { Media(\"photo\").frame(width: 200, height: 40) }.mask(\"shimmer\") }"), title: "", size: size, state: [:])
        var alphas: [Double] = []
        screen.draw { _, canvas, _ in
            alphas.append(canvas.alpha)
            return true
        }
        screen.frame(size, scale: 1, time: 0.8)
        XCTAssertGreaterThan(alphas.count, 10)
        XCTAssertGreaterThan(try XCTUnwrap(alphas.max()), 0.95)
        XCTAssertLessThan(try XCTUnwrap(alphas.min()), 0.4)
        XCTAssertEqual(try XCTUnwrap(screen.painter.wake), 1.0 / 60, accuracy: 1e-9)
    }
}
