import XCTest
@testable import LoomTools

final class CodeMarksTests: XCTestCase {
    private func mark(_ line: Int, _ message: String = "", isError: Bool = true, range: NSRange = NSRange(location: 0, length: 1), hasQuickFix: Bool = false) -> CodeDiagnosticMark {
        CodeDiagnosticMark(line: line, column: 1, range: range, message: message, isError: isError, hasQuickFix: hasQuickFix)
    }

    func testAMarkStaysInsideTheText() {
        func shown(_ location: Int, _ length: Int) -> NSRange? { mark(1, range: NSRange(location: location, length: length)).shown(in: 10) }
        XCTAssertEqual(shown(2, 3), NSRange(location: 2, length: 3))
        XCTAssertEqual(shown(8, 9), NSRange(location: 8, length: 2))
        XCTAssertEqual(shown(9, 0), NSRange(location: 9, length: 1))
        XCTAssertNil(shown(10, 1))
        XCTAssertNil(shown(-1, 1))
    }

    func testALineShowsItsFirstError() {
        let shown = CodeDiagnosticMark.byLine([mark(2, "a", isError: false), mark(2, "b"), mark(2, "c"), mark(3, "d", isError: false), mark(3, "e", isError: false), mark(0, "f")])
        XCTAssertEqual(shown.mapValues(\.message), [2: "b", 3: "d"])
    }

    func testTheWaveEndsWithItsWord() {
        let wave = LoomCodeWave(under: CGRect(x: 10, y: 0, width: 7, height: 20))
        XCTAssertEqual(wave.points, [CGPoint(x: 10, y: 18.5), CGPoint(x: 13, y: 17), CGPoint(x: 16, y: 20), CGPoint(x: 17, y: 17)])
        XCTAssertEqual(wave.frame, CGRect(x: 10, y: 17, width: 10, height: 4))
        XCTAssertEqual(LoomCodeWave(under: CGRect(x: 0, y: 0, width: 30, height: 9)).frame.width, 30)
        XCTAssertEqual(LoomCodeWave(under: CGRect(x: 4, y: 0, width: 0, height: 9)).points.count, 1)
    }

    func testMarksStandInARowAfterTheLine() {
        var marks = LoomCodeLineMarks(after: CGRect(x: 5, y: 10, width: 95, height: 20), width: 200)
        XCTAssertEqual(marks.swatch(), CGRect(x: 112, y: 14.5, width: 11, height: 11))
        XCTAssertEqual(marks.swatch(), CGRect(x: 127, y: 14.5, width: 11, height: 11))
        XCTAssertTrue(marks.hasRoomForMessage)
        XCTAssertEqual(marks.message(20), CGRect(x: 142, y: 12, width: 34, height: 16))
        XCTAssertEqual(marks.message(90), CGRect(x: 142, y: 12, width: 48, height: 16))
        XCTAssertTrue(marks.hasRoomForPicture)
        XCTAssertEqual(marks.picture(), CGRect(x: 142, y: 12.5, width: 17, height: 15))
        XCTAssertFalse(marks.hasRoomForMessage)
        XCTAssertTrue(marks.hasRoomForPicture)
        XCTAssertEqual(marks.swatch()?.minX, 163)
        XCTAssertFalse(marks.hasRoomForPicture)
        XCTAssertNil(marks.swatch())
        XCTAssertNil(marks.swatch())
    }

    func testMarksFollowTheLastLetterOfALine() {
        func anchor(_ text: String, _ location: Int, _ length: Int) -> Int { LoomCodeLineMarks.anchor(of: NSRange(location: location, length: length), in: text as NSString) }
        XCTAssertEqual(anchor("ab\ncd", 0, 3), 1)
        XCTAssertEqual(anchor("ab\r\ncd", 0, 4), 1)
        XCTAssertEqual(anchor("ab\ncd", 3, 2), 4)
        XCTAssertEqual(anchor("a👋\n", 0, 4), 2)
        XCTAssertEqual(anchor("\nab", 0, 1), 0)
        XCTAssertEqual(anchor("a\n\nb", 2, 1), 2)
    }

    func testPictureNames() {
        XCTAssertEqual(LoomCodePicture("sf:star.fill").name, "star.fill")
        XCTAssertEqual(LoomCodePicture("icon.chat").name, "icon.chat")
        XCTAssertEqual(["star.fill", "4k", "Star", "a/b", "", "sf:", "é"].map { LoomCodePicture($0).isSymbol }, [true, true, false, false, false, false, false])
    }
}
