import Foundation
import XCTest
@testable import LoomUI

final class PagingInputTests: XCTestCase {
    private struct Input: LoomPagingInput {
        struct Phase: LoomPagingPhase {
            let rawValue: UInt
            static let began = Self(rawValue: 1)
            static let changed = Self(rawValue: 4)
            static let ended = Self(rawValue: 8)
            static let cancelled = Self(rawValue: 16)
            static let mayBegin = Self(rawValue: 32)
        }

        var phase: Phase = []
        var momentumPhase: Phase = []
        var scrollingDeltaX: CGFloat = 0
        var scrollingDeltaY: CGFloat = 0
        var timestamp: TimeInterval = 0
        var pagingScrollInverted = true
    }

    func testRightToLeftDragMirrorsAdmissionTrackingAndRelease() {
        var paging = LoomPaging()
        func send(_ input: Input) -> (consumed: Bool, step: LoomPaging.Step) {
            paging.handle(input, rightToLeft: true) { $0 == -4 }
        }

        let begin = send(Input(phase: .began, scrollingDeltaX: 4))
        guard case (true, .begin(-4)) = begin else { return XCTFail("Expected RTL begin") }
        let track = send(Input(phase: .changed, scrollingDeltaX: 8, timestamp: 0.02))
        guard case (true, .track(-8)) = track else { return XCTFail("Expected RTL tracking") }
        let end = send(Input(phase: .ended, timestamp: 0.05))
        guard case let (true, .release(velocity)) = end else { return XCTFail("Expected release") }
        XCTAssertEqual(velocity, -240, accuracy: 0.001)
        XCTAssertFalse(paging.isPaging)
        for phase in [Input.Phase.began, .ended] {
            let momentum = send(Input(momentumPhase: phase))
            guard case (true, .none) = momentum else { return XCTFail("Expected momentum to be consumed") }
        }
        XCTAssertFalse(send(Input(momentumPhase: .began)).consumed)
    }

    func testDeniedDragPassesThroughUntilEnd() {
        var paging = LoomPaging()
        var attempts: [CGFloat] = []
        for phase in [Input.Phase.began, .changed, .ended] {
            let input = Input(phase: phase, scrollingDeltaX: 5, pagingScrollInverted: false)
            let result = paging.handle(input, rightToLeft: false) { delta in
                attempts.append(delta)
                return false
            }
            guard case (false, .none) = result else { return XCTFail("Denied drag was handled") }
        }
        XCTAssertEqual(attempts, [-5])
        XCTAssertFalse(paging.isPaging)
        let next = Input(phase: .began, scrollingDeltaX: 5)
        XCTAssertTrue(paging.handle(next, rightToLeft: false) { $0 == 5 }.consumed)
    }
}
