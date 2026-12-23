import Foundation
import InputDataUI
import LoomCore
import LoomUI
import SettingsState
import XCTest
#if os(macOS)
import PlatformMac
#endif

final class PortabilityTests: XCTestCase {
    func testPreviewRejectsStaleAndCrossDraftImages() throws {
        let bytes = [UInt8](repeating: 255, count: 8 * 4 * 4)
        #if os(macOS)
        let image = try XCTUnwrap(PlatformImage.straightRGBA(width: 8, height: 4, bytes: Data(bytes)))
        #else
        let image = try XCTUnwrap(LoomPixelImage(width: 8, height: 4, bytesPerRow: 32, pixels: bytes))
        #endif
        var preview = ProxyPreview(), other = ProxyPreview()
        let old = preview.image(for: "first")
        let current = preview.image(for: "second")
        let foreign = other.image(for: "second")
        var resolved: [String] = []
        let source = LoomChainedImageSource(.prefix(ProxyPreview.prefix), fallback: nil, localSize: { name, scale in
            preview.link(for: name) == nil ? nil : image.pointSize(scale: scale)
        }) { name, _, _, _, update in
            guard let link = preview.link(for: name) else { return nil }
            resolved.append(link)
            update(image, false)
            return nil
        }
        XCTAssertNil(source.imageSize(old, scale: 2))
        XCTAssertNil(source.imageSize(foreign, scale: 2))
        XCTAssertEqual(source.imageSize(current, scale: 2), CGSize(width: 4, height: 2))
        XCTAssertTrue(resolved.isEmpty)
        var delivered: [String] = []
        for name in [old, foreign, current] {
            _ = source.loadImage(name, size: .zero, scale: 2) { value, _ in
                XCTAssertTrue(value === image)
                delivered.append(name)
            }
        }
        _ = preview.image(for: "")
        XCTAssertNil(source.imageSize(current, scale: 2))
        _ = source.loadImage(current, size: .zero, scale: 2) { _, _ in XCTFail("Cleared image was served") }
        XCTAssertEqual(delivered, [current])
        XCTAssertEqual(resolved, ["second"])
    }
}
