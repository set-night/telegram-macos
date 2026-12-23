@testable import LoomDesktop
import CLoomHost
import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest

final class SilhouetteTests: XCTestCase {
    private let bar = "Rect().fill(\"#00ff00\").frame(width: 20, height: 100)"

    private func shot(_ body: String, theme: String = "Day", scale: Int = 1) throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let page = folder.appendingPathComponent("page.loom"), picture = folder.appendingPathComponent("page.png")
        try Data("ZStack { \(body) }.frame(width: 60, height: 60)".utf8).write(to: page)
        let options = try Options([page.path, "--size", "60x60", "--scale", "\(scale)", "--theme", theme, "--shot", picture.path])
        XCTAssertTrue(try Desktop.run(Screen(options), options))
        return try Data(contentsOf: picture)
    }

    private func cut(_ look: String, _ art: String? = nil) -> String {
        "ZStack { \(art ?? bar) }.frame(width: 60, height: 60).alphaMorphology(\(look))"
    }

    private func plain(_ width: Int, _ color: String) -> String {
        "Rect().fill(\"\(color)\").frame(width: \(width), height: 100)"
    }

    func testTheRadiusGrowsAndShrinksTheShapeInDayAndNight() throws {
        for theme in ["Day", "Night"] {
            for scale in [1, 2] {
                for (radius, width) in [(0, 20), (3, 26), (-3, 14)] {
                    XCTAssertEqual(try shot(cut("radius: \(radius), color: \"accent\""), theme: theme, scale: scale), try shot(plain(width, "accent"), theme: theme, scale: scale), "\(theme) \(scale)x \(radius)")
                }
            }
        }
        XCTAssertNotEqual(try shot(cut("color: \"text\"")), try shot(cut("color: \"text\""), theme: "Night"))
    }

    func testWithoutAColorTheShapeIsWhite() throws {
        XCTAssertEqual(try shot(cut("radius: 2")), try shot(cut("radius: 2, color: \"#ffffff\"")))
    }

    func testTheBlurComesAfterTheRadiusAndTheThresholdCutsIt() throws {
        let sharp = try shot(plain(26, "#ff0000"))
        let soft = try shot(cut("radius: 3, blur: 2, color: \"#ff0000\""))
        XCTAssertNotEqual(soft, sharp)
        XCTAssertNotEqual(soft, try shot(cut("radius: 3, blur: 1, color: \"#ff0000\"")))
        XCTAssertEqual(try shot(cut("radius: 3, blur: 2, threshold: 0.5, color: \"#ff0000\"")), sharp)
        let wide = try shot(cut("radius: 3, blur: 2, threshold: 0.5, softness: 0.4, color: \"#ff0000\""))
        XCTAssertNotEqual(wide, sharp)
        XCTAssertNotEqual(wide, soft)
    }

    func testTheThresholdDropsFaintArtwork() throws {
        let faint = plain(20, "#000000") + ".opacity(0.25)"
        XCTAssertEqual(try shot(cut("radius: 3, threshold: 0.5, softness: 0.05, color: \"#ff0000\"", faint)), try shot(""))
        XCTAssertEqual(try shot(cut("radius: 3, threshold: 0.1, softness: 0.05, color: \"#ff0000\"", faint)), try shot(plain(26, "#ff0000")))
    }

    func testAnInvertedShapeIsAHoleInItsFrame() throws {
        for theme in ["Day", "Night"] {
            let sides = "HStack(spacing: 0) { \(plain(17, "accent")) Rect().fill(\"clear\").frame(width: 26, height: 60) \(plain(17, "accent")) }"
            XCTAssertEqual(try shot(cut("radius: 3, invert: true, color: \"accent\""), theme: theme), try shot(sides, theme: theme), theme)
            XCTAssertEqual(try shot(cut("invert: true, color: \"accent\"", ""), theme: theme), try shot(plain(60, "accent"), theme: theme), theme)
        }
    }

    func testTheOpacityOfTheViewFadesTheFinishedShape() throws {
        let look = "radius: 3, threshold: 0.6, softness: 0.05, color: \"#ff0000\""
        let faded = try shot(cut(look) + ".opacity(0.5)")
        XCTAssertNotEqual(faded, try shot(""))
        XCTAssertNotEqual(faded, try shot(cut(look)))
        XCTAssertEqual(faded, try shot("ZStack { \(cut(look)) }.opacity(0.5)"))
    }

    func testAViewWithoutTheModifierIsDrawnAsBefore() throws {
        let art = bar + ".cornerRadius(6).opacity(0.7)"
        XCTAssertEqual(try shot(cut("null", art)), try shot(art))
        let e = try element("Rect().frame(width: 10, height: 10)")
        var canvas = Canvas()
        canvas.alpha = 0.5
        XCTAssertNil(Silhouette(e, e.frame.size, &canvas, try Palette(file: nil, name: "Day"), .app))
        XCTAssertEqual(canvas.alpha, 0.5)
    }

    func testTheNumbersFollowThePlanAndTheScaleOfTheView() throws {
        let e = try element("Rect().frame(width: 10, height: 20).alphaMorphology(radius: -90, blur: 9, threshold: 0.75, softness: 0.4, invert: true, color: \"#ff8040@0.5\")")
        let palette = try Palette(file: nil, name: "Day")
        for (trust, limit) in [(LoomTrust.app, Float(64)), (.untrusted, 8)] {
            var canvas = Canvas()
            canvas.alpha = 0.5
            canvas.t = Affine.scale(0.5, 0.5).then(.translation(3, 4))
            let silhouette = try XCTUnwrap(Silhouette(e, e.frame.size, &canvas, palette, trust))
            silhouette.finish()
            let look = silhouette.look, blur = min(9, limit) / 2
            XCTAssertEqual([look.radius, look.blur, silhouette.reach], [-limit / 2, blur, limit / 2 + 3 * blur])
            XCTAssertEqual(look.gain, 2.5, accuracy: 1e-5)
            XCTAssertEqual(look.bias, -1.375, accuracy: 1e-5)
            XCTAssertEqual(look.tint_gain, -0.25, accuracy: 1e-5)
            XCTAssertEqual(look.tint_bias, 0.25, accuracy: 1e-5)
            XCTAssertEqual(look.tint, 0xff8040ff)
            XCTAssertEqual([look.a, look.b, look.c, look.d], [0.5, 0, 0, 0.5])
            XCTAssertEqual([look.x, look.y, look.width, look.height], [3, 4, 10, 20])
            XCTAssertEqual(canvas.alpha, 1)
        }
    }

    private func element(_ source: String) throws -> Element {
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil))
        let session = LoomLayoutSession(document: try LoomCompiler.compile(source), measurer: type)
        func find(_ e: Element) -> Element? { e.kind == .rect ? e : e.children.lazy.compactMap(find).first }
        return try XCTUnwrap(find(session.layout(in: CGSize(width: 100, height: 100))))
    }
}
