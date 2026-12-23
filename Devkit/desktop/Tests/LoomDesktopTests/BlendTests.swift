@testable import LoomDesktop
import LoomCompiler
import XCTest

final class BlendTests: XCTestCase {
    private func shot(_ body: String) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile(body), title: "", size: CGSize(width: 60, height: 40), state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["blend.loom", "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func over(_ base: String, _ top: String) -> String {
        "ZStack { Rect().fill(\"\(base)\").frame(width: 60, height: 40)\n\(top) }.frame(width: 60, height: 40)"
    }

    func testNamesOfCoreAnimationMixInDisplayColors() {
        XCTAssertEqual(Blend("multiply")?.linear, true)
        XCTAssertEqual(Blend("multiplyBlendMode")?.linear, false)
        XCTAssertEqual(Blend("multiply")?.mode, Blend("multiplyBlendMode")?.mode)
        XCTAssertEqual(Blend("plusL"), Blend("linearDodgeBlendMode"))
        XCTAssertEqual(Blend("plusD"), Blend("linearBurnBlendMode"))
        for name in ["", "normal", "sourceOver", "plusLBlendMode", "BlendMode"] { XCTAssertNil(Blend(name), name) }
    }

    func testAViewIsMixedWithWhatIsBehindIt() throws {
        let half = "Rect().fill(\"#ff0000\").frame(width: 30, height: 20)"
        let expected = try shot(over("#0000ff", "Rect().fill(\"#ff00ff\").frame(width: 30, height: 20)"))
        XCTAssertEqual(try shot(over("#0000ff", half + ".blend(\"plusL\")")), expected)
        XCTAssertEqual(try shot(over("#0000ff", half + ".blend(\"screen\")")), expected)
        XCTAssertNotEqual(try shot(over("#0000ff", half)), expected)
        XCTAssertEqual(try shot(over("#0000ff", half + ".blend(\"normal\")")), try shot(over("#0000ff", half)))
    }

    func testOnlyTheFillOfAViewIsMixed() throws {
        let child = "Rect().fill(\"#00ff00\").frame(width: 10, height: 10)"
        let mixed = "ZStack { \(child) }.frame(width: 30, height: 20).background(\"#ff0000\").blend(\"plusL\")"
        let plain = "ZStack { \(child) }.frame(width: 30, height: 20).background(\"#ff00ff\")"
        XCTAssertEqual(try shot(over("#0000ff", mixed)), try shot(over("#0000ff", plain)))
    }

    func testACutoutIsNotDrawnAsAShape() throws {
        let empty = try shot(over("#0000ff", ""))
        for name in ["destinationOut", "sourceOut"] {
            XCTAssertEqual(try shot(over("#0000ff", "Circle().fill(\"#ff0000\").frame(width: 20, height: 20).blend(\"\(name)\")")), empty, name)
        }
    }

    func testAMixedViewIsCutByTheCornersOfItsParent() throws {
        func rows(_ heights: [Int], _ blend: String) -> String {
            let rows = heights.map { "Rect().fill(\"#ff0000\").frame(width: 40, height: \($0))\(blend)" }.joined(separator: "\n")
            return over("#0000ff", "VStack(spacing: 0) { \(rows) }.frame(width: 40, height: 30).cornerRadius(15).clip()")
        }
        let whole = try shot(over("#0000ff", "Rect().fill(\"#ff0000\").frame(width: 40, height: 30).cornerRadius(15).blend(\"plusL\")"))
        for heights in [[30], [12, 18]] { XCTAssertEqual(try shot(rows(heights, ".blend(\"plusL\")")), whole, "\(heights)") }
        XCTAssertNotEqual(try shot(rows([30], "")), whole)
    }

    func testAGradientIsMixed() throws {
        let gradient = "Rect().frame(width: 60, height: 40).gradient(colors: [\"#000000\", \"#ff0000\"], angle: 90)"
        let mixed = try shot(over("#0000ff", gradient + ".blend(\"plusL\")"))
        XCTAssertNotEqual(mixed, try shot(over("#0000ff", gradient)))
        XCTAssertNotEqual(mixed, try shot(over("#0000ff", "")))
    }

    #if !os(Android)
    private let conic = "gradient(type: \"conic\", colors: [\"#ff0000\", \"#ff0000\", \"#000000\", \"#000000\"], stops: [0, 0.5, 0.5, 1]"

    func testRadialAndConicGradientsAreMixedLikeAColor() throws {
        for name in ["plusL", "multiply", "softLightBlendMode", "luminosityBlendMode"] {
            let color = try shot(over("#c06040", "Rect().fill(\"#4080a0\").frame(width: 30, height: 20).cornerRadius(6).blend(\"\(name)\")"))
            for type in ["radial", "conic"] {
                let gradient = "Rect().frame(width: 30, height: 20).gradient(type: \"\(type)\", colors: [\"#4080a0\", \"#4080a0\"]).cornerRadius(6)"
                XCTAssertEqual(try shot(over("#c06040", gradient + ".blend(\"\(name)\")")), color, "\(type) \(name)")
                XCTAssertNotEqual(try shot(over("#c06040", gradient)), color, "\(type) \(name)")
            }
        }
    }

    func testAMixedConicGradientKeepsItsCenterAndItsAngle() throws {
        for place in [")", ", center: [0.25, 0.75])", ", startAngle: 1.5707963267948966)", ", startAngle: 0).keyframes(startAngle: [0, 3.141592653589793], duration: 1, curve: \"linear\").scrub(by: 0.5)"] {
            let gradient = "Rect().frame(width: 40, height: 20).\(conic)\(place)"
            let magenta = gradient.replacingOccurrences(of: "#ff0000", with: "#ff00ff").replacingOccurrences(of: "#000000", with: "#0000ff")
            XCTAssertEqual(try shot(over("#0000ff", gradient + ".blend(\"plusL\")")), try shot(over("#0000ff", magenta)), place)
        }
    }

    func testAMixedGradientStaysInPlaceUnderTheCornersOfItsParent() throws {
        func cut(_ gradient: String) throws -> Data {
            try shot(over("#0000ff", "ZStack { Rect().frame(width: 60, height: 40).\(gradient).blend(\"plusL\") }.frame(width: 40, height: 30).cornerRadius(15).clip()"))
        }
        let whole = try shot(over("#0000ff", "Rect().frame(width: 40, height: 30).\(conic)).cornerRadius(15).blend(\"plusL\")"))
        XCTAssertEqual(try cut(conic + ", center: [0.5, 0.375])"), whole)
        XCTAssertNotEqual(try cut(conic + ")"), whole)
    }

    func testAGradientWithTooManyStopsAndATurnedOneAreDrawnAsUsual() throws {
        let many = (0..<17).map { $0 % 2 == 0 ? "\"#ff0000\"" : "\"#00ff00\"" }.joined(separator: ", ")
        for type in ["radial", "conic"] {
            for shape in ["colors: [\(many)])", "colors: [\"#ff0000\", \"#00ff00\"]).rotation(30)"] {
                let gradient = "Rect().frame(width: 30, height: 20).gradient(type: \"\(type)\", \(shape)"
                XCTAssertEqual(try shot(over("#0000ff", gradient + ".blend(\"plusL\")")), try shot(over("#0000ff", gradient)), "\(type) \(shape)")
            }
        }
    }
    #endif
}
