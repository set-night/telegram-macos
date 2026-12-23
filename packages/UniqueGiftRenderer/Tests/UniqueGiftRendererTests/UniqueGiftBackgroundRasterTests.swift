import XCTest
@testable import UniqueGiftRenderer

extension UniqueGiftPixels {
    func pixel(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let start = y * bytesPerRow + x * 4
        return (Int(bytes[start + 2]), Int(bytes[start + 1]), Int(bytes[start]), Int(bytes[start + 3]))
    }
}

func makeCircleMask(asymmetric: Bool = false, size: Int = 96) -> UniqueGiftMask {
    let middle = Double(size) / 2, values = (0 ..< size * size).map { index -> UInt8 in
        let (x, y) = (Double(index % size) + 0.5, Double(index / size) + 0.5)
        return asymmetric ? (y < middle ? 255 : 0) : UInt8(max(0, min(1, middle - 7.5 - hypot(x - middle, y - middle))) * 255)
    }
    return UniqueGiftMask(width: size, height: size, values: values)!
}

final class UniqueGiftBackgroundRasterTests: XCTestCase {
    private let colors = UniqueGiftColors(centerRGB: 0xd18c96, edgeRGB: 0x8a4a5a, patternRGB: 0x3d1520)

    private func draw(_ geometry: UniqueGiftBackgroundGeometry, _ glyph: UniqueGiftMask? = nil, scale: CGFloat = 1, placeholder: Bool = false) -> UniqueGiftPixels {
        UniqueGiftBackgroundRaster.draw(geometry: geometry, colors: colors, glyph: glyph, scale: scale, placeholder: placeholder)!
    }

    private func channels(_ rgb: UInt32) -> [CGFloat] { [16, 8, 0].map { CGFloat(rgb >> $0 & 0xff) } }

    private func assertClose(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ expected: [CGFloat], _ tolerance: CGFloat = 1, line: UInt = #line) {
        for (value, wanted) in zip([pixel.r, pixel.g, pixel.b], expected) { XCTAssertEqual(CGFloat(value), wanted, accuracy: tolerance, line: line) }
        XCTAssertEqual(pixel.a, 255, line: line)
    }

    private func base(_ geometry: UniqueGiftBackgroundGeometry, _ point: CGPoint) -> [CGFloat] {
        let ellipse = geometry.gradientEllipse, share = min(1, hypot((point.x - ellipse.center.x) / ellipse.radii.width, (point.y - ellipse.center.y) / ellipse.radii.height))
        return geometry.gradientFrame.contains(point) ? zip(channels(colors.center), channels(colors.edge)).map { $0 + ($1 - $0) * share } : channels(colors.edge)
    }

    func testEveryPixelOfTheGradientFollowsTheFormula() {
        let geometries: [UniqueGiftBackgroundGeometry] = [
            .item(size: CGSize(width: 110, height: 154), giftCenterY: 60, cornerRadius: 0), .header(size: CGSize(width: 390, height: 240)),
            .profile(size: CGSize(width: 380, height: 300), avatarCenter: CGPoint(x: 190, y: 110), avatarSize: 100, defaultHeight: 300, gradientCenter: CGPoint(x: 0.5, y: 0.4)),
        ]
        for geometry in geometries {
            for scale in [1, 2] as [CGFloat] {
                let drawn = draw(geometry, scale: scale)
                XCTAssertEqual([drawn.width, drawn.height], [Int(geometry.size.width * scale), Int(geometry.size.height * scale)])
                for y in stride(from: 0, to: drawn.height, by: 3) {
                    for x in stride(from: 0, to: drawn.width, by: 3) {
                        assertClose(drawn.pixel(x, y), base(geometry, CGPoint(x: (CGFloat(x) + 0.5) / scale, y: (CGFloat(y) + 0.5) / scale)))
                    }
                }
            }
        }
    }

    func testGlyphsAreTintedByTheirDistance() {
        for (size, scale) in [(CGSize(width: 114, height: 114), 2), (CGSize(width: 90, height: 140), 1), (CGSize(width: 600, height: 240), 2)] as [(CGSize, CGFloat)] {
            let geometry = UniqueGiftBackgroundGeometry.item(size: size, giftCenterY: size.height / 2, cornerRadius: 16)
            var only = geometry
            only.patternOnly = true
            let plain = draw(geometry, scale: scale), drawn = draw(geometry, makeCircleMask(), scale: scale), alone = draw(only, makeCircleMask(), scale: scale)
            XCTAssertTrue(draw(only, scale: scale).bytes.allSatisfy { $0 == 0 })
            let items = geometry.patternItems().filter { CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2).contains($0.frame) }
            XCTAssertGreaterThan(items.count, 3)
            for item in items {
                let (x, y) = (Int(item.frame.midX * scale), Int(item.frame.midY * scale)), under = plain.pixel(x, y)
                let alpha = 0.48 * max(0, 1 - hypot((item.frame.midX - size.width / 2) / 190, (item.frame.midY - size.height / 2) / (size.height / 2)))
                assertClose(drawn.pixel(x, y), zip([under.r, under.g, under.b], channels(colors.pattern)).map { CGFloat($0) * (1 - alpha) + $1 * alpha }, 2)
                XCTAssertEqual(CGFloat(alone.pixel(x, y).a), alpha * 255, accuracy: 2)
            }
        }
    }

    func testGlyphsStandUpright() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 200, height: 200), giftCenterY: 100, cornerRadius: 0)
        let plain = draw(geometry), drawn = draw(geometry, makeCircleMask(asymmetric: true)), item = geometry.patternItems()[0].frame
        let (x, top, bottom) = (Int(item.midX), Int(item.minY + item.height * 0.25), Int(item.minY + item.height * 0.75))
        XCTAssertNotEqual(drawn.pixel(x, top).r, plain.pixel(x, top).r)
        XCTAssertEqual(drawn.pixel(x, bottom).r, plain.pixel(x, bottom).r)
    }

    func testOverlappingGlyphsAddUpLikeAScreen() {
        let items = [UniqueGiftPatternItem](repeating: UniqueGiftPatternItem(frame: CGRect(x: 0, y: 0, width: 4, height: 4), alpha: 0.5), count: 2)
        let full = UniqueGiftMask(width: 8, height: 8, values: [UInt8](repeating: 255, count: 64))!
        let pattern = UniqueGiftPattern(items, glyph: full, scale: 1, width: 4, height: 4)
        for value in pattern.values { XCTAssertEqual(value, 0.75, accuracy: 0.001) }
    }

    func testAGlyphKeepsItsWeightAtEverySizeAndOffset() {
        let mask = makeCircleMask(), weight = mask.values.reduce(0) { $0 + CGFloat($1) } / 255 / CGFloat(96 * 96)
        for (size, offset) in [(5, 0.3), (18, 0), (21.5, 0.75), (52, 0.5), (130, 0.2)] as [(CGFloat, CGFloat)] {
            let item = UniqueGiftPatternItem(frame: CGRect(x: 3 + offset, y: 2 + offset, width: size, height: size), alpha: 1)
            let sum = UniqueGiftPattern([item], glyph: mask, scale: 1, width: 160, height: 160).values.reduce(0, +)
            XCTAssertEqual(CGFloat(sum), weight * size * size, accuracy: size * size * 0.002 + 0.01)
        }
    }

    func testCornersAreRoundAndSymmetric() {
        let drawn = draw(.item(size: CGSize(width: 90, height: 60), giftCenterY: 30, cornerRadius: 16)), sum = (0 ..< 20).reduce(0) { sum, y in (0 ..< 20).reduce(sum) { $0 + drawn.pixel($1, y).a } }
        XCTAssertEqual(drawn.pixel(0, 0).a, 0)
        XCTAssertEqual(drawn.pixel(45, 0).a, 255)
        XCTAssertEqual(drawn.pixel(0, 30).a, 255)
        XCTAssertEqual(Double(sum) / 255, 400 - 256 * (1 - Double.pi / 4), accuracy: 3)
        for y in 0 ..< 60 {
            for x in 0 ..< 90 {
                XCTAssertEqual(drawn.pixel(x, y).a, drawn.pixel(89 - x, y).a)
                XCTAssertEqual(drawn.pixel(x, y).a, drawn.pixel(x, 59 - y).a)
            }
        }
    }

    func testAPlaceholderIsTheEdgeColor() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 40, height: 40.5), giftCenterY: 20, cornerRadius: 0)
        let drawn = draw(geometry, makeCircleMask(), placeholder: true)
        XCTAssertEqual([drawn.width, drawn.height, drawn.bytesPerRow], [40, 41, 192])
        assertClose(drawn.pixel(20, 20), channels(colors.edge), 0.5)
        XCTAssertEqual([drawn.pixel(20, 0).a, drawn.pixel(20, 40).a], [128, 255])
        XCTAssertEqual([draw(geometry).pixel(20, 0).a, draw(geometry).pixel(20, 40).a], [255, 191])
    }

    func testColorsAreConvertedBeforeTheyAreMixed() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 60, height: 60), giftCenterY: 30, cornerRadius: 0)
        let swapped = UniqueGiftBackgroundRaster.draw(geometry: geometry, colors: colors, glyph: makeCircleMask(), scale: 1) { UniqueGiftBackgroundRaster.Color($0.z, $0.y, $0.x) }!
        let drawn = draw(geometry, makeCircleMask())
        for index in stride(from: 0, to: 60 * 60, by: 7) {
            let (a, b) = (drawn.pixel(index % 60, index / 60), swapped.pixel(index % 60, index / 60))
            XCTAssertEqual([a.r, a.g, a.b], [b.b, b.g, b.r])
        }
    }

    func testMaskAndTemplate() {
        let mask = UniqueGiftMask(width: 2, height: 1, alphaOf: [1, 2, 3, 40, 5, 6, 7, 250])!
        XCTAssertEqual(mask.values, [40, 250])
        XCTAssertEqual(Array(mask.template.bytes.prefix(8)), [40, 40, 40, 40, 250, 250, 250, 250])
        XCTAssertNil(UniqueGiftMask(width: 2, height: 2, values: [1]))
        XCTAssertNil(UniqueGiftMask(width: 2, height: 1, alphaOf: [1, 2, 3]))
        XCTAssertNil(UniqueGiftBackgroundRaster.draw(geometry: .item(size: .zero, giftCenterY: 0, cornerRadius: 0), colors: colors, glyph: nil, scale: 2))
    }
}
