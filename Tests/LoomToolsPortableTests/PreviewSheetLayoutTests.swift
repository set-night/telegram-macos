import XCTest
@testable import LoomTools

final class PreviewSheetLayoutTests: XCTestCase {
    private func layout(_ count: Int, _ width: CGFloat = 400, _ height: CGFloat = 300) -> LoomPreviewSheetLayout {
        LoomPreviewSheetLayout(images: Array(repeating: CGSize(width: width, height: height), count: count))
    }

    func testThePreviewsFillUpToThreeColumns() {
        XCTAssertEqual([1, 2, 3, 4, 5, 7].map { layout($0).width }, [432, 848, 1264, 848, 1264, 1264])
        XCTAssertEqual([1, 2, 3, 4, 5, 7].map { layout($0).height }, [362, 362, 362, 712, 712, 1062])
    }

    func testACellHasLimits() {
        XCTAssertEqual(layout(1, 100, 100).width, 322)
        XCTAssertEqual(layout(1, 2000, 2000).width, 552)
        XCTAssertEqual(layout(1, 2000, 2000).height, 822)
    }

    func testTheFirstRowIsAtTheTop() {
        let sheet = layout(5)
        XCTAssertEqual(sheet.label(0), CGRect(x: 16, y: 681, width: 400, height: 18))
        XCTAssertEqual(sheet.label(4), CGRect(x: 432, y: 331, width: 400, height: 18))
        XCTAssertEqual(sheet.image(1), CGRect(x: 432, y: 372, width: 400, height: 300))
    }

    func testAPreviewIsCenteredAndNeverEnlarged() {
        XCTAssertEqual(layout(1, 100, 100).image(0), CGRect(x: 111, y: 22, width: 100, height: 100))
        XCTAssertEqual(layout(1, 1040, 400).image(0), CGRect(x: 16, y: 222, width: 520, height: 200))
        XCTAssertEqual(layout(1, 520, 1520).image(0), CGRect(x: 146, y: 22, width: 260, height: 760))
    }
}
