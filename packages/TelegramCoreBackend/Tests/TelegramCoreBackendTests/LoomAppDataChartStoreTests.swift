import LoomCore
import SwiftSignalKit
import TelegramCore
import XCTest
@testable import TelegramCoreBackend

final class LoomAppDataChartStoreTests: XCTestCase {
    func testRevenueChartsDoNotOfferADayZoom() {
        let charts = LoomAppDataChartStore { _ in LoomAppDataChartData(x: [1_700_000_000], series: []) }
        for (kind, expected) in [(LoomAppDataChartStore.Kind.currency, false), (.hourlyStep, false), (.step, true), (.twoAxisStep, true)] {
            var requests = [Int64]()
            let record = charts.record(kind.rawValue, .Loaded(token: "token", data: ""), kind: kind, seriesCount: 1, detail: { _, x in requests.append(x); return .single(nil) })
            guard case let .record(fields) = record, let source = fields["source"]?.asString else { return XCTFail(kind.rawValue) }
            XCTAssertEqual(fields["zoomable"], .bool(expected), kind.rawValue)
            charts.detail(source: source, x: 1_700_000_000_000)?.start().dispose()
            XCTAssertEqual(requests, expected ? [1_700_000_000_000] : [], kind.rawValue)
        }
    }
}
