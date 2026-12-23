import LoomCore
import LoomCoreAnimation
@testable import LoomUI
import XCTest

private final class ScreenStub: LoomFrameScreen {
    let frameRate: Int
    init(_ frameRate: Int) { self.frameRate = frameRate }
    func makeDisplayLink(_ step: @escaping (LoomFrameTick) -> Void) -> LoomDisplayLink? { nil }
}

final class ScreenRateTests: XCTestCase {
    func testABenchReplacesTheRateOfTheScreen() {
        let saved = LoomFrameClock.benchRate
        defer { LoomFrameClock.benchRate = saved }
        LoomFrameClock.benchRate = nil
        XCTAssertEqual(ScreenStub(144).loomMaximumFramesPerSecond, 144)
        LoomFrameClock.benchRate = 60
        XCTAssertEqual(ScreenStub(144).loomMaximumFramesPerSecond, 60)
    }
}
