#if DEBUG || LOOM_BENCH
import LoomBenchSupport
import XCTest

final class CommitMeterTests: XCTestCase {
    private final class Transactions: CommitHost {
        var now = 0.0
        var open = 0
        var pending = false
        var sent = 0
        var calls: [String] = []
        var duringCommit: (() -> Void)?

        func begin() {
            calls.append("begin")
            open += 1
        }

        func commit() {
            calls.append("commit")
            now += 0.25
            if open == 1, let duringCommit {
                self.duringCommit = nil
                duringCommit()
            }
            open = max(0, open - 1)
            if open == 0, !pending { sent += 1 }
        }

        func probe() -> () -> Bool {
            calls.append("probe")
            now += 10
            let before = sent
            return { self.sent != before }
        }

        func change() { if open == 0 { pending = true } }

        func flush() {
            guard pending, open == 0 else { return }
            pending = false
            sent += 1
        }
    }

    private let host = Transactions()
    private lazy var meter = CommitMeter(host)

    private func begin() {
        meter.begin()
        host.begin()
    }

    func testNestedTransactionsAreOneCommit() {
        meter.probes = true
        begin()
        begin()
        meter.commit()
        begin()
        meter.commit()
        XCTAssertEqual(meter.commits, 0)
        XCTAssertEqual(meter.seconds, 0)
        meter.commit()
        XCTAssertEqual(meter.commits, 1)
        XCTAssertEqual(meter.seconds, 0.25, "only the outer commit, without the probe")
        XCTAssertEqual(host.calls, ["begin", "begin", "commit", "begin", "commit", "probe", "commit"])
    }

    func testWithoutProbesOnlyTheTimeCounts() {
        begin()
        meter.commit()
        host.change()
        meter.countImplicit()
        XCTAssertEqual(meter.commits, 0)
        XCTAssertEqual(meter.seconds, 0.25)
        XCTAssertEqual(host.calls, ["begin", "commit"])
    }

    func testCommitInsideAnImplicitTransactionCountsWithIt() {
        meter.probes = true
        host.change()
        begin()
        meter.commit()
        XCTAssertEqual(meter.commits, 0)
        meter.countImplicit()
        host.flush()
        XCTAssertEqual(meter.commits, 1)
        XCTAssertEqual(host.sent, 1)
        XCTAssertEqual(host.calls.suffix(3), ["begin", "probe", "commit"])
    }

    func testNoPendingChangesAreNoCommit() {
        meter.probes = true
        meter.countImplicit()
        XCTAssertEqual(meter.commits, 0)
        XCTAssertEqual(meter.seconds, 0)
        XCTAssertEqual(host.calls, ["begin", "probe", "commit"])
    }

    func testImplicitCountWaitsForTheOpenTransaction() {
        meter.probes = true
        host.change()
        begin()
        meter.countImplicit()
        XCTAssertEqual(host.calls, ["begin"])
        XCTAssertEqual(meter.commits, 0)
        meter.commit()
        meter.countImplicit()
        XCTAssertEqual(meter.commits, 1)
    }

    func testCommitWithoutBeginLeavesTheNextOneOutermost() {
        meter.probes = true
        meter.commit()
        meter.commit()
        XCTAssertEqual(host.calls, ["commit", "commit"])
        XCTAssertEqual(meter.commits, 0)
        begin()
        meter.commit()
        XCTAssertEqual(meter.commits, 1)
        XCTAssertEqual(meter.seconds, 0.25)
    }

    func testTransactionsLeftOpenDuringACommitDoNotHideTheNextOne() {
        meter.probes = true
        begin()
        host.duringCommit = { [meter] in meter.begin() }
        meter.commit()
        begin()
        meter.commit()
        XCTAssertEqual(meter.commits, 2)
        XCTAssertEqual(meter.seconds, 0.5)
    }

    func testRandomSessionsCountWhatIsSent() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let host = Transactions(), meter = CommitMeter(host)
            meter.probes = true
            var open = 0, own = 0, steps: [String] = []
            func countImplicit() {
                let before = host.sent
                meter.countImplicit()
                own += host.sent - before
            }
            for _ in 0..<40 {
                switch Int.random(in: 0..<6, using: &random) {
                case 0, 1:
                    steps.append("begin")
                    meter.begin()
                    host.begin()
                    open += 1
                case 2, 3:
                    guard open > 0 else { continue }
                    steps.append("commit")
                    meter.commit()
                    open -= 1
                case 4:
                    steps.append("change")
                    host.change()
                default:
                    steps.append("flush")
                    countImplicit()
                    host.flush()
                }
            }
            for _ in 0..<open { meter.commit() }
            countImplicit()
            host.flush()
            XCTAssertEqual(meter.commits, host.sent - own, steps.joined(separator: " "))
        }
    }
}
#endif
