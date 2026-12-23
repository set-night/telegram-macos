import Foundation
import PlatformServices
import SwiftSignalKit
@testable import TelegramUtils
import XCTest

final class InputSourcesTests: XCTestCase {
    func testKeyboardChangeOnlyReachesLiveEmojiSources() {
        let center = NotificationCenter()
        let keyboard = Platform.headless().input
        let active = InputSources(center: center) { Platform.headless().input }
        var other: InputSources? = InputSources(center: center) { Platform.headless().input }
        let released = { [weak other] in other == nil }
        let initial = expectation(description: "Both initial keyboard locales")
        initial.expectedFulfillmentCount = 2
        var live: [[String]] = [], retired: [[String]] = []
        let first = active.value.start(next: { live.append($0); if live.count == 1 { initial.fulfill() } })
        let second = other!.value.start(next: { retired.append($0); if retired.count == 1 { initial.fulfill() } })
        defer { first.dispose(); second.dispose() }
        wait(for: [initial], timeout: 2)
        other = nil
        XCTAssertTrue(released())
        withExtendedLifetime(active) {
            center.post(name: keyboard.keyboardSelectionDidChange, object: keyboard)
            center.post(name: keyboard.keyboardSelectionDidChange, object: nil)
        }
        XCTAssertEqual(live, [[keyboard.keyboardLocale], keyboard.keyboardLanguages])
        XCTAssertEqual(retired, [[keyboard.keyboardLocale]])
    }
}
