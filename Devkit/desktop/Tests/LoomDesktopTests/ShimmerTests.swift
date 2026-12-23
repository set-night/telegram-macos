@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ShimmerTests: XCTestCase {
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

    private func gradient(_ fields: [String: Value], _ time: Double) throws -> ShimmerGradient {
        let value = Value.record(LoomRecord(fields.merging(["type": "shimmer"]) { $1 }))
        return try XCTUnwrap(ShimmerGradient(value, CGSize(width: 200, height: 50), Palette(file: nil, name: "Day"), at: time))
    }

    private func ink(_ gradient: Gradient, _ at: Double) throws -> Ink {
        let above = try XCTUnwrap(gradient.stops.firstIndex { $0.at >= at }), to = gradient.stops[above]
        guard above > 0, to.at > at else { return to.ink }
        let from = gradient.stops[above - 1]
        return from.ink.mixed(to.ink, (at - from.at) / (to.at - from.at))
    }

    func testAShimmerGradientMovesItsBandOverTheBaseColor() throws {
        let fields: [String: Value] = ["colors": ["#000000", "#ffffff"], "band": 100, "duration": 1]
        XCTAssertEqual(try gradient(fields, 0).gradient.stops.map(\.ink), [Ink(0, 0, 0), Ink(0, 0, 0)])
        for time in stride(from: 0.05, to: 1, by: 0.05) {
            let shimmer = try gradient(fields, time), stops = shimmer.gradient.stops
            let start: Double = LoomTimingCurve(.named("easeOut")).value(at: time) * 300 - 100
            XCTAssertEqual(stops.first?.at, 0)
            XCTAssertEqual(stops.last?.at, 1)
            XCTAssertEqual(stops.map(\.at), stops.map(\.at).sorted())
            for x in stride(from: 0.0, through: 200, by: 10) {
                let away: Double = abs(x - start - 50) / 50
                XCTAssertEqual(try ink(shimmer.gradient, x / 200).r, max(0, 1 - away), accuracy: 1e-6)
            }
            XCTAssertEqual(shimmer.next, 1.0 / 60)
        }
    }

    func testAShimmerGradientReadsItsAreaAndFill() throws {
        let clear = try gradient(["colors": ["clear", "#ffffff80"], "band": 100, "duration": 1], 0.5).gradient
        XCTAssertTrue(clear.stops.allSatisfy { $0.ink.r == 1 && $0.ink.g == 1 })
        XCTAssertEqual(clear.angle, 90)
        XCTAssertEqual(try gradient(["colors": ["#000000", "#ffffff"], "vertical": true], 0.5).gradient.angle, 180)
        let filled = try gradient(["colors": ["#00000080", "#ffffff", "#00000080"], "band": 100, "duration": 1], 0.3).gradient
        XCTAssertGreaterThan(filled.stops.map(\.ink.a).max() ?? 0, 0.7)
        let whole = try gradient(["colors": ["#000000", "#ffffff"], "band": 100, "duration": 1, "within": [400, 50], "at": [0, 0]], 0.4).gradient
        let part = try gradient(["colors": ["#000000", "#ffffff"], "band": 100, "duration": 1, "within": [400, 50], "at": [100, 0]], 0.4).gradient
        XCTAssertEqual(try ink(whole, 0.6).r, try ink(part, 0.1).r, accuracy: 1e-6)
    }

    func testTheBandStartsAndEndsOnWholePixels() throws {
        let value: Value = ["type": "shimmer", "colors": ["#00000040", "#ffffff"], "band": 90, "duration": 1], t = Affine(a: 1.5, b: 0, c: 0, d: 1.5, tx: 7.3, ty: 2.1)
        for time in stride(from: 0.05, to: 1, by: 0.05) {
            let shimmer = try XCTUnwrap(ShimmerGradient(value, CGSize(width: 200, height: 50), Palette(file: nil, name: "Day"), at: time) { t.snapped($0, scale: 2) })
            for stop in shimmer.gradient.stops where stop.at > 0 && stop.at < 1 {
                let pixel: Double = (stop.at * 200 * 1.5 + 7.3) * 2
                XCTAssertEqual(pixel, pixel.rounded(), accuracy: 1e-6)
            }
        }
    }

    func testAStaticShimmerRestsBetweenSweeps() throws {
        let fields: [String: Value] = ["colors": ["clear", "#ffffff"], "static": true]
        XCTAssertEqual(try gradient(fields, 0.3).next, 1.0 / 60)
        let resting = try gradient(fields, 0.9)
        XCTAssertEqual(resting.next, 1.1, accuracy: 1e-9)
        XCTAssertTrue(resting.gradient.stops.allSatisfy { $0.ink.a == 0 })
    }
}
