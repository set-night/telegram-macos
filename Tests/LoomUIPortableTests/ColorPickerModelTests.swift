import LoomCore
import XCTest
@testable import LoomUI

final class ColorPickerModelTests: XCTestCase {
    private let size = CGSize(width: 350, height: 122)

    private func picker(_ hex: String) -> ColorPickerState {
        var state = ColorPickerState()
        state.apply(hex)
        return state
    }

    func testTheKnobAndPointerFollowTheColor() {
        let picker = ColorPickerGeometry(size: size)
        XCTAssertEqual(picker.planeFrame, CGRect(x: 0, y: 0, width: 350, height: 82))
        XCTAssertEqual(picker.barFrame, CGRect(x: 42, y: 82, width: 266, height: 29))
        XCTAssertEqual(picker.knobFrame(LoomHSV(hue: 0.5, saturation: 0.5, brightness: 1)), CGRect(x: 152.5, y: 18.5, width: 45, height: 45))
        XCTAssertEqual(picker.knobFrame(LoomHSV(hue: 0, saturation: 1, brightness: 1)), CGRect(x: 0, y: 0, width: 45, height: 45))
        XCTAssertEqual(picker.knobFrame(LoomHSV(hue: 1, saturation: 0, brightness: 1)), CGRect(x: 305, y: 37, width: 45, height: 45))
        XCTAssertEqual([1, 0.5, 0].map { picker.pointerFrame($0) }, [36, 169, 302].map { CGRect(x: $0, y: 76, width: 12, height: 42) })
    }

    func testTheMarksPointAtEachOther() {
        XCTAssertEqual(ColorPickerGeometry.pointerMarks, [
            [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 11.5, y: 0.5), CGPoint(x: 6, y: 6.5)],
            [CGPoint(x: 0.5, y: 41.5), CGPoint(x: 6, y: 35.5), CGPoint(x: 11.5, y: 41.5)],
        ])
    }

    func testAPickerWithoutRoomKeepsItsColor() {
        let color = LoomHSV(hue: 0.3, saturation: 0.6, brightness: 0.9)
        let narrow = ColorPickerGeometry(size: CGSize(width: 60, height: 122)), flat = ColorPickerGeometry(size: CGSize(width: 350, height: 40))
        XCTAssertEqual(narrow.barFrame.width, 0)
        XCTAssertEqual(narrow.part(at: CGPoint(x: 42, y: 90), brightness: 1), .color)
        XCTAssertEqual(narrow.pick(.brightness, at: CGPoint(x: 10, y: 90), dragging: true, from: color), color)
        XCTAssertEqual(flat.planeFrame.height, 0)
        XCTAssertEqual(flat.pick(.color, at: CGPoint(x: 10, y: 20), dragging: true, from: color), color)
    }

    func testAPickerLowerThanItsBarHasNoPlane() {
        let low = CGSize(width: 350, height: 30), picker = ColorPickerGeometry(size: low)
        XCTAssertEqual(picker.planeFrame.size, CGSize(width: 350, height: 0))
        XCTAssertEqual(picker.knobFrame(LoomHSV(hue: 0.5, saturation: 0.5, brightness: 1)), CGRect(x: 152.5, y: 0, width: 45, height: 45))
        var state = self.picker("#2481cc")
        let color = state.hsv
        XCTAssertEqual(state.press(at: CGPoint(x: 200, y: 25), in: low), "#2481cc")
        XCTAssertNil(state.drag(to: CGPoint(x: 300, y: 5), in: low))
        XCTAssertEqual(state.hsv, color)
        _ = state.press(at: CGPoint(x: 175, y: 10), in: low)
        XCTAssertEqual(state.drag(to: CGPoint(x: 400, y: 10), in: low), "#000000")
        XCTAssertEqual(state.hsv.hue, color.hue)
    }

    func testAHostMayPickWithoutAPlane() {
        let low = CGSize(width: 350, height: 30), flat = CGSize(width: 350, height: 40)
        var state = ColorPickerState(picksWithoutPlane: true)
        state.apply("#2481cc")
        let brightness = state.hsv.brightness
        _ = state.press(at: CGPoint(x: 210, y: 25), in: low)
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0.6, saturation: 1, brightness: brightness))
        _ = state.drag(to: CGPoint(x: 280, y: 5), in: low)
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0.8, saturation: 1, brightness: brightness))
        _ = state.press(at: CGPoint(x: 0, y: 20), in: flat)
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0, saturation: 0, brightness: brightness))
    }

    func testAPositionThatIsNoNumberEndsAtTheEdge() {
        for picksWithoutPlane in [false, true] {
            let picker = ColorPickerGeometry(size: CGSize(width: 350, height: 122), picksWithoutPlane: picksWithoutPlane)
            let color = LoomHSV(hue: 0.3, saturation: 0.6, brightness: 0.9)
            XCTAssertEqual(picker.pick(.color, at: CGPoint(x: CGFloat.infinity, y: .nan), dragging: true, from: color), LoomHSV(hue: 1, saturation: 0, brightness: 0.9))
        }
    }

    func testEveryByteSurvivesTheConversion() {
        for byte in 0...255 {
            let pair = String(format: "%02x", byte)
            for hex in ["#\(pair)28c8", "#c8\(pair)28", "#28c8\(pair)", "#\(pair)\(pair)\(pair)", "#\(pair)\(pair)5a"] {
                XCTAssertEqual(LoomHSV(hex: hex)?.hex, hex)
            }
        }
    }

    func testHexIsRoundedClampedAndPadded() {
        XCTAssertEqual(LoomHSV(hue: 0, saturation: 1, brightness: 1.5).hex, "#ff0000")
        XCTAssertEqual(LoomHSV(hue: 0, saturation: 0, brightness: -1).hex, "#000000")
        XCTAssertEqual(LoomHSV(hue: 1, saturation: 0.5, brightness: 0.5).hex, "#804040")
        XCTAssertEqual(LoomHSV(hue: 2.0 / 3, saturation: 1, brightness: 1.0 / 255).hex, "#000001")
    }

    func testOnlySixHexDigitsAreAColor() {
        XCTAssertEqual(["2481CC", "#2481ccff"].map { LoomHSV(hex: $0)?.hex }, ["#2481cc", "#2481cc"])
        for text in ["", "#", "#12345", "+12345", "#+12345", "-12345", "#zzzzzz", "red", "##12345"] { XCTAssertNil(LoomHSV(hex: text), text) }
    }

    func testAPressPicksItsPartAndKeepsItForTheDrag() {
        var state = picker("#ff0000")
        XCTAssertEqual(state.press(at: CGPoint(x: 241.5, y: 97), in: size), "#400000")
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0, saturation: 1, brightness: 0.25))
        XCTAssertEqual(state.drag(to: CGPoint(x: 175, y: 10), in: size), "#800000")
        XCTAssertEqual(state.release(), "#800000")
        XCTAssertEqual(state.press(at: CGPoint(x: 175, y: 77), in: size), "#800000")
        XCTAssertEqual(state.drag(to: CGPoint(x: 42, y: 40), in: size), "#ff0000")
        XCTAssertEqual(state.press(at: CGPoint(x: 105, y: 41), in: size), "#99ff80")
        XCTAssertNotNil(state.drag(to: CGPoint(x: 140, y: 97), in: size))
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0.4, saturation: 0, brightness: 1))
    }

    func testADragReportsOnlyNewColorsAndEveryPressAndReleaseReports() {
        var state = picker("#ff0000")
        let point = CGPoint(x: 175, y: 41)
        XCTAssertNil(state.drag(to: point, in: size))
        XCTAssertNil(state.release())
        XCTAssertEqual(state.press(at: point, in: size), "#80ffff")
        XCTAssertNil(state.drag(to: point, in: size))
        XCTAssertEqual(state.drag(to: CGPoint(x: 70, y: 0), in: size), "#ccff00")
        XCTAssertEqual(state.release(), "#ccff00")
        XCTAssertNil(state.release())
        XCTAssertNil(state.drag(to: point, in: size))
        XCTAssertEqual(state.press(at: CGPoint(x: 70, y: 0), in: size), "#ccff00")
        state.cancel()
        XCTAssertNil(state.drag(to: point, in: size))
        XCTAssertNil(state.release())
        XCTAssertEqual(state.hsv.hex, "#ccff00")
    }

    func testOnlyADragStopsOnePointFromTheEdge() {
        var state = picker("#2481cc")
        _ = state.press(at: CGPoint(x: 0, y: 30), in: size)
        XCTAssertEqual(state.hsv.hue, 0)
        _ = state.drag(to: CGPoint(x: -40, y: -10), in: size)
        XCTAssertEqual([state.hsv.hue, state.hsv.saturation], [1.0 / 350, 1])
        _ = state.drag(to: CGPoint(x: 900, y: 300), in: size)
        XCTAssertEqual([state.hsv.hue, state.hsv.saturation], [1, 0])
        _ = state.drag(to: CGPoint(x: CGFloat.nan, y: .nan), in: size)
        XCTAssertTrue([state.hsv.hue, state.hsv.saturation].allSatisfy { (0...1).contains($0) })
    }

    func testBlackKeepsTheHueWhenTheScreenEchoesIt() {
        var state = picker("#2481cc")
        let hue = state.hsv.hue, saturation = state.hsv.saturation
        _ = state.press(at: CGPoint(x: 100, y: 97), in: size)
        XCTAssertEqual(state.drag(to: CGPoint(x: 500, y: 97), in: size), "#000000")
        state.apply("#000000")
        XCTAssertEqual(state.hsv, LoomHSV(hue: hue, saturation: saturation, brightness: 0))
    }

    func testTheFirstColorOfTheScreenCanBeThePickedOne() {
        var state = ColorPickerState()
        for text in [nil, "", "red"] { state.apply(text) }
        _ = state.press(at: CGPoint(x: 140, y: 41), in: size)
        XCTAssertEqual(state.drag(to: CGPoint(x: 140, y: 400), in: size), "#ffffff")
        state.apply(state.release())
        XCTAssertEqual(state.hsv, LoomHSV(hue: 0.4, saturation: 0, brightness: 1))
    }

    func testTheScreensColorWinsOnceItChanges() {
        var state = picker("#2481cc")
        _ = state.press(at: CGPoint(x: 175, y: 41), in: size)
        let picked = state.hsv
        for color in ["#2481cc", nil, "", "red"] { state.apply(color) }
        XCTAssertEqual(state.hsv, picked)
        state.apply("#ff6a00")
        XCTAssertEqual(state.hsv.hex, "#ff6a00")
        state.apply("#2481cc")
        XCTAssertEqual(state.hsv.hex, "#2481cc")
    }

    func testOnlyChangedPartsAreRedrawn() {
        let color = LoomHSV(hue: 0.2, saturation: 0.4, brightness: 0.6)
        func needed(_ change: (inout LoomHSV) -> Void) -> ColorPickerRedraw {
            var next = color
            change(&next)
            return .needed(from: color, to: next)
        }
        XCTAssertEqual(needed { _ in }, [])
        XCTAssertEqual(needed { $0.brightness = 0.5 }, [.plane, .knob])
        XCTAssertEqual(needed { $0.hue = 0.5 }, [.bar, .knob])
        XCTAssertEqual(needed { $0.saturation = 0.5 }, [.bar, .knob])
        XCTAssertEqual(needed { ($0.hue, $0.brightness) = (0, 0) }, .all)
    }

    func testTheKnobStaysOnPixelsAndDrawsTheRest() {
        let knob = CGRect(x: 10.3, y: 4.75, width: 45, height: 45)
        for (scale, x, y) in [(1, 10, 4), (2, 10, 4.5), (4, 10.25, 4.75)] as [(CGFloat, CGFloat, CGFloat)] {
            let placement = ColorPickerKnobPlacement(knob, scale: scale)
            XCTAssertEqual(placement.frame, CGRect(x: x, y: y, width: 46, height: 46))
            XCTAssertEqual(placement.phase.x, 10.3 - x, accuracy: 1e-12)
            XCTAssertEqual(placement.phase.y, 4.75 - y, accuracy: 1e-12)
        }
    }

    func testPicturesAreRoundedUpAndHaveALimit() throws {
        let pixels = try XCTUnwrap(LoomRasterExtent.pixels(CGSize(width: 10.2, height: 4), scale: 1.5))
        XCTAssertEqual([pixels.width, pixels.height], [16, 6])
        XCTAssertNotNil(LoomRasterExtent.pixels(CGSize(width: 4096, height: 1), scale: 2))
        for size in [CGSize(width: 4096.5, height: 1), CGSize(width: 1, height: 4097), CGSize(width: 0, height: 1), CGSize(width: 1, height: -1), CGSize(width: CGFloat.nan, height: 1), CGSize(width: CGFloat.infinity, height: 1)] {
            XCTAssertNil(LoomRasterExtent.pixels(size, scale: 2))
        }
    }
}
