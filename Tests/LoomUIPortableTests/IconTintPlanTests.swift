import LoomCore
@testable import LoomUI
import XCTest

final class IconTintPlanTests: XCTestCase {
    private let red = LoomColor(red: 1, green: 0, blue: 0, alpha: 1)
    private let blue = LoomColor(red: 0, green: 0, blue: 1, alpha: 1)

    private func tint(_ width: CGFloat = 4, _ height: CGFloat = 2, scale: CGFloat = 1, zoom: CGFloat = 1, flipX: Bool = false, flipY: Bool = false) -> LoomIconTint {
        LoomIconTint(size: CGSize(width: width, height: height), scale: scale, backingScale: 2, zoom: zoom, flipsHorizontally: flipX, flipsVertically: flipY)
    }

    func testAScaleOfZeroUsesTheScreen() {
        XCTAssertEqual(tint(scale: 0).scale, 2)
        XCTAssertEqual(tint(scale: 1).scale, 1)
        XCTAssertEqual(tint(scale: 3).scale, 3)
    }

    func testZoomChangesTheArea() {
        XCTAssertEqual(tint(4, 2, zoom: 1.5).area, CGRect(x: 0, y: 0, width: 6, height: 3))
        XCTAssertEqual(tint(4, 2, scale: 2).area, CGRect(x: 0, y: 0, width: 4, height: 2))
    }

    func testOnlyAPictureInItsOwnPixelsIsRecolored() throws {
        let picture = try makePixelImage(width: 8, height: 4)
        XCTAssertEqual(tint(scale: 2).drawing(picture, color: red), .recolor(red))
        XCTAssertEqual(tint(scale: 0).drawing(picture, color: red), .recolor(red))
        XCTAssertEqual(tint(scale: 1).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(4, 3, scale: 2).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(5, 2, scale: 2).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(scale: 2, flipX: true).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(scale: 2, flipY: true).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(scale: 2, zoom: 2).drawing(picture, color: red), .mask(red))
        XCTAssertEqual(tint(scale: 2).drawing(picture, color: nil), .copy)
    }

    func testATintedIconIsDrawnOnce() throws {
        let tints = LoomIconTints(), picture = try makePixelImage(width: 4, height: 2), other = try makePixelImage(width: 4, height: 2), made = try makePixelImage(width: 4, height: 2)
        var drawings: [LoomIconTint.Drawing] = []
        func image(_ color: LoomColor?, _ tint: LoomIconTint, from source: LoomPixelImage? = nil) -> LoomPixelImage {
            tints.image(source ?? picture, color: color, tint: tint) { drawings.append($0); return made }
        }
        XCTAssertTrue(image(red, tint()) === made)
        XCTAssertTrue(image(red, tint()) === made)
        XCTAssertEqual(drawings, [.recolor(red)])
        _ = image(blue, tint())
        _ = image(red, tint(scale: 2))
        _ = image(red, tint(flipX: true))
        _ = image(red, tint(flipY: true))
        _ = image(red, tint(5, 2))
        _ = image(red, tint(4, 3))
        _ = image(red, tint(), from: other)
        XCTAssertEqual(drawings.count, 8)
        for next in [tint(scale: 2), tint(flipX: true), tint(flipY: true), tint(5, 2), tint(4, 3)] { _ = image(red, next) }
        _ = image(blue, tint())
        _ = image(red, tint())
        _ = image(red, tint(), from: other)
        XCTAssertEqual(drawings.count, 8)
    }

    func testCopiesZoomedAndLargeIconsAreNotKept() throws {
        let tints = LoomIconTints(), picture = try makePixelImage(width: 4, height: 2)
        var drawn = 0
        func draw(_ color: LoomColor?, _ tint: LoomIconTint, width: Int = 4, height: Int = 2) throws -> Int {
            let made = try makePixelImage(width: width, height: height)
            drawn = 0
            for _ in 0..<2 { _ = tints.image(picture, color: color, tint: tint) { _ in drawn += 1; return made } }
            return drawn
        }
        XCTAssertEqual(try draw(nil, tint()), 2)
        XCTAssertEqual(try draw(red, tint(zoom: 2)), 2)
        XCTAssertEqual(try draw(red, tint(64, 64)), 1)
        XCTAssertEqual(try draw(red, tint(65, 64)), 2)
        XCTAssertEqual(try draw(red, tint(64, 65)), 2)
        XCTAssertEqual(try draw(red, tint(60, 60), width: 128, height: 128), 1)
        XCTAssertEqual(try draw(red, tint(61, 61), width: 128, height: 129), 2)
    }
}

private func makePixelImage(width: Int, height: Int) throws -> LoomPixelImage {
    #if canImport(CoreGraphics)
    let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    return try XCTUnwrap(context.makeImage())
    #else
    return try XCTUnwrap(LoomPixelImage(width: width, height: height, bytesPerRow: width * 4, pixels: [UInt8](repeating: 0, count: width * height * 4)))
    #endif
}
