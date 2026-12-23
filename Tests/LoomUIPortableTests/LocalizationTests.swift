import LoomUI
import XCTest

final class LocalizationTests: XCTestCase {
    func testTheAppsStringsComeBeforeTheBundle() {
        let saved = uiLocalizationFunc
        defer { uiLocalizationFunc = saved }
        uiLocalizationFunc = nil
        XCTAssertEqual(localizedString("Loom.Missing.Key"), "Loom.Missing.Key")
        uiLocalizationFunc = { "<\($0)>" }
        XCTAssertEqual(localizedString("Loom.Missing.Key"), "<Loom.Missing.Key>")
    }
}
