import LoomCore
@testable import LoomUI
import XCTest

private final class HapticHostStub: LoomHapticHost {
    var presentsHaptics = true
    var hapticAction = LoomHapticAction(isHandled: true, count: 1, age: 0)
    var hapticTime = 10.0
    var played: [(kind: LoomHapticKind, timing: LoomHapticTiming)] = []
    var scheduled: [(delay: Double, run: () -> Void)] = []

    func performHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming) { played.append((kind, timing)) }
    func scheduleHaptic(after delay: Double, _ work: @escaping () -> Void) { scheduled.append((delay, work)) }
}

final class HapticPlayerTests: XCTestCase {
    private let rhythm: Value = .list([.string("generic"), .int(40), .string("alignment"), .string("levelChange")])

    private func setup(_ budget: LoomHapticBudget = .plugin) throws -> (HapticHostStub, LoomHapticPlayer) {
        let host = HapticHostStub()
        return (host, try XCTUnwrap(LoomHapticPlayer.ready(nil, budget: budget, host: host)))
    }

    func testAPlayerIsKeptUntilItsBudgetChanges() throws {
        let (host, player) = try setup()
        XCTAssertTrue(LoomHapticPlayer.ready(player, budget: .plugin, host: host) === player)
        let next = try XCTUnwrap(LoomHapticPlayer.ready(player, budget: .app, host: host))
        XCTAssertFalse(next === player)
        XCTAssertEqual(next.gate.budget, .app)
        host.presentsHaptics = false
        var asked = false
        XCTAssertNil(LoomHapticPlayer.ready(player, budget: { asked = true; return .plugin }(), host: host))
        XCTAssertFalse(asked)
    }

    func testATapNeedsAFreshUserAction() throws {
        let (host, player) = try setup()
        player.play(.levelChange, timing: .drawCompleted)
        XCTAssertEqual(host.played.map(\.kind), [.levelChange])
        XCTAssertEqual(host.played.map(\.timing), [.drawCompleted])
        host.hapticAction = LoomHapticAction(isHandled: false, count: 2, age: 2.5)
        player.play(.generic, timing: .now)
        XCTAssertEqual(host.played.count, 1)
        host.hapticAction = LoomHapticAction(isHandled: false, count: 2, age: 1.5)
        player.play(.generic, timing: .now)
        XCTAssertEqual(host.played.count, 2)
        host.hapticAction = LoomHapticAction(isHandled: true, count: 0, age: 0)
        player.play(.generic, timing: .now)
        player.play(pattern: rhythm)
        XCTAssertEqual(host.played.count, 2)
        XCTAssertTrue(host.scheduled.isEmpty)
        XCTAssertEqual(player.gate.refusedCalls, 3)
    }

    func testTapsAreCountedOnTheClockOfTheHost() throws {
        let (host, player) = try setup(.app)
        for _ in 0..<40 { player.play(.generic, timing: .now) }
        XCTAssertEqual(host.played.count, LoomHapticBudget.app.tapsPerSecond)
        host.hapticTime = 11.5
        player.play(.generic, timing: .now)
        XCTAssertEqual(host.played.count, LoomHapticBudget.app.tapsPerSecond + 1)
    }

    func testAPatternStartsAtOnceAndSchedulesTheRest() throws {
        let (host, player) = try setup()
        player.play(pattern: rhythm)
        XCTAssertEqual(host.played.map(\.kind), [.generic])
        XCTAssertEqual(host.scheduled.map { ($0.delay * 1000).rounded() }, [40, 60])
        host.scheduled.forEach { $0.run() }
        XCTAssertEqual(host.played.map(\.kind), [.generic, .alignment, .levelChange])
        XCTAssertTrue(host.played.allSatisfy { $0.timing == .now })
    }

    func testANewPatternDropsTheStepsOfTheLastOne() throws {
        let (host, player) = try setup()
        player.play(pattern: rhythm)
        let stale = host.scheduled
        host.scheduled = []
        player.play(pattern: .list([.int(10), .string("alignment")]))
        stale.forEach { $0.run() }
        XCTAssertEqual(host.played.map(\.kind), [.generic])
        host.scheduled.forEach { $0.run() }
        XCTAssertEqual(host.played.map(\.kind), [.generic, .alignment])
    }

    func testAnEmptyOrRefusedPatternLeavesTheRunningOneAlone() throws {
        let (host, player) = try setup()
        player.play(pattern: rhythm)
        player.play(pattern: .list([.int(10)]))
        player.play(pattern: .string("generic"))
        host.hapticAction = LoomHapticAction(isHandled: false, count: 0, age: 0)
        player.play(pattern: rhythm)
        XCTAssertEqual(host.scheduled.count, 2)
        host.scheduled.forEach { $0.run() }
        XCTAssertEqual(host.played.count, 3)
        XCTAssertEqual(player.gate.refusedCalls, 1)
    }

    func testScheduledStepsStopWhenTheViewIsGone() throws {
        let host = HapticHostStub()
        var player = LoomHapticPlayer.ready(nil, budget: .plugin, host: host)
        player?.play(pattern: rhythm)
        host.presentsHaptics = false
        host.scheduled[0].run()
        XCTAssertEqual(host.played.count, 1)
        host.presentsHaptics = true
        player = nil
        host.scheduled[1].run()
        XCTAssertEqual(host.played.count, 1)
    }
}
