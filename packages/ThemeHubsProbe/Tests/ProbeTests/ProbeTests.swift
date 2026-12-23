import AppKit
import ColorPalette
import Colors
import LoomCore
import LoomUI
import PlatformMac
import PlatformServices
import XCTest
@testable import NewTheme
@testable import OldTheme

final class ProbeTests: XCTestCase {
    private func picture(_ width: Int, _ height: Int, space: CGColorSpace = deviceColorSpace) -> CGImage {
        LoomRaster.image(in: CGRect(x: 0, y: 0, width: width, height: height), scale: 1, flipped: false, space: space) { context in
            for index in 0 ..< width * height {
                let x = index % width, y = index / width
                context.setFillColor(red: CGFloat(x) / CGFloat(width), green: CGFloat(y) / CGFloat(height), blue: CGFloat((x * 7 + y * 13) % 32) / 31, alpha: CGFloat((x + y) % 5 + 1) / 5)
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }!
    }
    private func bytes(_ image: CGImage?) -> Data? { image?.dataProvider?.data as Data? }

    func testPlatformIsTheMac() { XCTAssertTrue(Platform.current is MacPlatform) }

    func testGradientArtworkIsByteIdentical() {
        let sets: [[PlatformColor]] = [[PlatformColor(0xff3300), PlatformColor(0x0066ff)], NewTheme.premiumGradient, [PlatformColor(0x00ff00, 0.4), PlatformColor(0xff00ff, 0.9)],
                                       [PlatformColor(space: .displayP3, components: [1, 0, 0, 1]), PlatformColor(0x102030)], [PlatformColor(0x123456)], []]
        for colors in sets {
            for scale in [1, 2] as [CGFloat] {
                for rotated in [false, true] {
                    for radius in [nil, 0, 6] as [CGFloat?] {
                        let size = CGSize(width: 32, height: 20)
                        let new = NewTheme.renderThemeArtwork(size, [.gradient(colors, cornerRadius: radius)], rotated: rotated, scale: scale)
                        let old = OldTheme.renderThemeArtwork(size, [.gradient(colors, cornerRadius: radius)], rotated: rotated, scale: scale)
                        XCTAssertEqual(bytes(new), bytes(old)); XCTAssertEqual(new.colorSpace, old.colorSpace)
                        if colors.count > 1 { XCTAssertTrue(bytes(new)!.contains { $0 != 0 }) }
                    }
                }
            }
        }
        let shape = CGSize(width: 40, height: 24)
        XCTAssertEqual(bytes(NewTheme.generateShapeImage(shape, fill: .gradient(colors: NewTheme.premiumGradient, cornerRadius: 12), icon: picture(16, 16))),
                       bytes(OldTheme.generateShapeImage(shape, fill: .gradient(colors: OldTheme.premiumGradient, cornerRadius: 12), icon: picture(16, 16))))
    }

    func testAverageColorsAreIdentical() {
        for image in [picture(1, 1), picture(37, 23), picture(400, 800), picture(64, 64, space: CGColorSpace(name: CGColorSpace.displayP3)!)] {
            let source = LoomImage(image, size: image.size)
            XCTAssertEqual(NewTheme.averageColor(of: source), OldTheme.averageColor(of: source))
            XCTAssertEqual(NewTheme.getAverageColor(source), OldTheme.getAverageColor(source))
        }
        let empty = LoomImage(size: CGSize(width: 4, height: 4))
        XCTAssertEqual(NewTheme.getAverageColor(empty), OldTheme.getAverageColor(empty))
    }

    func testWallpaperCachesAgree() {
        defer { NewTheme.clearWallpapers(); OldTheme.clearWallpapers() }
        let size = CGSize(width: 300, height: 200), solid = TableBackgroundMode.color(color: PlatformColor(0x112233).cgColor)
        let image = LoomImage(picture(8, 8)), tiled = TableBackgroundMode.tiled(image: image)
        NewTheme.cacheBackground(.color(1), palette: whitePalette, size: size, background: solid, scaleFactor: 1); OldTheme.cacheBackground(.color(1), palette: whitePalette, size: size, background: solid, scaleFactor: 1)
        NewTheme.cacheBackground(.none, palette: whitePalette, size: size, background: .plain, scaleFactor: 1); OldTheme.cacheBackground(.none, palette: whitePalette, size: size, background: .plain, scaleFactor: 1)
        NewTheme.cacheBackground(.builtin, palette: whitePalette, size: size, background: tiled, scaleFactor: 1); OldTheme.cacheBackground(.builtin, palette: whitePalette, size: size, background: tiled, scaleFactor: 1)
        let expected: [(NewTheme.Wallpaper, OldTheme.Wallpaper, ColorPalette, CGSize, CGFloat, TableBackgroundMode?)] = [
            (.color(1), .color(1), whitePalette, CGSize(width: 150, height: 90), 2, solid), (.color(1), .color(1), dayClassicPalette, size, 1, solid),
            (.none, .none, whitePalette, size, 1, .plain), (.builtin, .builtin, whitePalette, size, 1, tiled),
            (.color(2), .color(2), whitePalette, size, 1, nil), (.color(1), .color(1), whitePalette, size, 2, nil), (.color(1), .color(1), darkPalette, size, 1, nil),
            (.none, .none, dayClassicPalette, size, 1, nil), (.none, .none, darkPalette, size, 1, nil), (.builtin, .builtin, dayClassicPalette, size, 1, nil),
        ]
        for (new, old, palette, size, scale, mode) in expected {
            XCTAssertEqual(NewTheme.cachedBackground(new, palette: palette, size: size, scaleFactor: scale), mode)
            XCTAssertEqual(OldTheme.cachedBackground(old, palette: palette, size: size, scaleFactor: scale), mode)
        }
        for index in 10 ..< 60 { NewTheme.cacheBackground(.color(index), palette: whitePalette, size: size, background: solid, scaleFactor: 1) }
        XCTAssertLessThanOrEqual((10 ..< 60).filter { NewTheme.cachedBackground(.color($0), palette: whitePalette, size: size, scaleFactor: 1) != nil }.count, 20)
        withExtendedLifetime(image) {}
    }

    func testInstalledFilterFollowsTheCurrentTheme() {
        defer { ContentFilter.current = .none; CGContext.applyContentFilter = nil }
        func display() -> Data? {
            let context = CGContext.bitmap(size: CGSize(width: 16, height: 16), scale: 1, clear: true)
            context.draw(picture(16, 16), in: CGRect(x: 0, y: 0, width: 16, height: 16))
            return bytes(context.displayImage(content: true))
        }
        let plain = display()
        NewTheme.installContentFilter()
        XCTAssertEqual(display(), plain)
        ContentFilter.current = .monochrome
        let gray = [UInt8](display()!)
        XCTAssertNotEqual(Data(gray), plain)
        XCTAssertTrue(stride(from: 0, to: gray.count, by: 4).allSatisfy { abs(Int(gray[$0]) - Int(gray[$0 + 1])) <= 1 && abs(Int(gray[$0 + 1]) - Int(gray[$0 + 2])) <= 1 })
        ContentFilter.current = .none
        XCTAssertEqual(display(), plain)
    }

    func testSearchIconsUseTheThemeColor() {
        NewTheme.TelegramThemeHooks.source = LoomImage(picture(24, 24), size: CGSize(width: 12, height: 12))
        let theme = SearchTheme(.white, PlatformColor(0x336699), { "" }, .black, .black)
        XCTAssertEqual(bytes(theme.image(.iconSearchField, scale: 2)), bytes(NewTheme.TelegramThemeHooks.source.precomposed(PlatformColor(0x336699).cgColor, scale: 2)))
    }
}
