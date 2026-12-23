import XCTest
import LoomCore
@testable import LoomUI

final class WaveformModelTests: XCTestCase {
    func testMetricsClampValuesAndReadBottomAlignment() {
        let metrics = WaveformMetrics(.record([
            "width": .double(0.2),
            "gap": .double(-1),
            "min": .double(-2),
            "max": .double(7),
            "radius": .double(3),
            "alignment": .string("bottom")
        ]))
        XCTAssertEqual(metrics.bar, 0.5)
        XCTAssertEqual(metrics.gap, 0)
        XCTAssertEqual(metrics.minHeight, 0)
        XCTAssertEqual(metrics.maxHeight, 7)
        XCTAssertEqual(metrics.radius, 3)
        XCTAssertTrue(metrics.alignsToBottom)
        XCTAssertEqual(WaveformMetrics(.string("invalid")), WaveformMetrics())
    }

    func testTrimAndPlayedWidthMatchHostRules() {
        XCTAssertEqual(WaveformProgress.trim(min: 2, max: 8), 2..<8)
        XCTAssertEqual(WaveformProgress.trim(min: 0, max: 0), 0..<CGFloat.greatestFiniteMagnitude)
        XCTAssertEqual(WaveformProgress.trim(min: 4, max: 4), 4..<4)
        XCTAssertEqual(WaveformProgress.trim(min: 0, max: -1), 0..<0)
        XCTAssertEqual(WaveformProgress.trim(min: .nan, max: 8), 0..<8)
        XCTAssertEqual(WaveformProgress.trim(min: 4, max: .nan), 4..<4)
        XCTAssertEqual(WaveformProgress.playedWidth(progress: 7, trim: 2..<8), 5)
        XCTAssertEqual(WaveformProgress.playedWidth(progress: .nan, trim: 2..<8), 0)
        XCTAssertEqual(WaveformProgress.playedWidth(progress: 1, trim: 2..<8), 0)
        XCTAssertEqual(WaveformProgress.playedWidth(progress: 20, trim: 2..<8), 6)
    }

    func testPeaksStayBetweenSilenceAndFull() {
        let peaks: [Value] = [.double(0.25), .int(3), .double(-1), .string("loud")]
        XCTAssertEqual(WaveformProgress.peaks(peaks), [0.25, 1, 0, 0])
        XCTAssertEqual(WaveformProgress.peaks(peaks, most: 2), [0.25, 1])
    }

    func testOnlyTheVisiblePeaksAreRead() {
        for (width, visible) in [(0, 0), (1, 0), (2, 1), (30, 10), (31, 10), (32, 11), (400, 100)] as [(CGFloat, Int)] {
            var read: [Int] = []
            let peaks = (0..<100).lazy.map { i -> Value in
                read.append(i)
                return .double(0.5)
            }
            let bars = WaveformBars.layout(peaks, metrics: WaveformMetrics(), height: 20, width: width, trim: 0..<100)
            XCTAssertEqual(read, Array(0..<visible))
            XCTAssertEqual(bars, WaveformBars.layout(peaks: Array(repeating: 0.5, count: 100), metrics: WaveformMetrics(), height: 20, width: width, trim: 0..<100))
        }
    }

    func testBarsFollowWidthMetricsAndTrim() {
        var metrics = WaveformMetrics()
        metrics.bar = 4
        metrics.gap = 2
        metrics.minHeight = 2
        metrics.maxHeight = 10
        metrics.radius = 5
        let bars = WaveformBars.layout(peaks: [0, 0.5, 1], metrics: metrics, height: 20, width: 15, trim: 5..<10)
        XCTAssertEqual(bars.count, 2)
        XCTAssertEqual(bars[0].rect, CGRect(x: 0, y: 9, width: 4, height: 2))
        XCTAssertEqual(bars[0].radius, 1)
        XCTAssertFalse(bars[0].inside)
        XCTAssertEqual(bars[1].rect, CGRect(x: 6, y: 7.5, width: 4, height: 5))
        XCTAssertEqual(bars[1].radius, 2)
        XCTAssertTrue(bars[1].inside)
    }

    func testBottomAlignedBarsAndWidthLimits() {
        var metrics = WaveformMetrics()
        metrics.bar = 2
        metrics.gap = 1
        metrics.minHeight = 1
        metrics.maxHeight = 8
        metrics.alignsToBottom = true
        let bars = WaveformBars.layout(peaks: [1, 0.5, 0.5], metrics: metrics, height: 10, width: 6, trim: 0..<100)
        XCTAssertEqual(bars.count, 2)
        XCTAssertEqual(bars[0].rect, CGRect(x: 0, y: 2, width: 2, height: 8))
        XCTAssertEqual(bars[1].rect, CGRect(x: 3, y: 6, width: 2, height: 4))
        XCTAssertEqual([0, 1, 2, 5, 6, 8].map { WaveformBars.most(metrics, width: $0) }, [0, 0, 1, 2, 2, 3])
        XCTAssertEqual(WaveformBars.layout(peaks: [1, 1, 1], metrics: metrics, height: 10, width: 5, trim: 0..<100).count, 2)
        XCTAssertTrue(WaveformBars.layout(peaks: [1], metrics: metrics, height: 10, width: 0, trim: 0..<100).isEmpty)
        metrics.gap = .infinity
        XCTAssertEqual(WaveformBars.most(metrics, width: 10), 0)
    }
}
