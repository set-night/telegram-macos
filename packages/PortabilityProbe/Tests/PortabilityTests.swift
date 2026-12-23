import Foundation
import InputDataUI
import LoomCore
import LoomUI
import SettingsState
import XCTest
@testable import LockdownDialogs
#if os(macOS)
import PlatformMac
#endif

final class PortabilityTests: XCTestCase {
    func testParticleFrameTracksReversalAndSuppressesReducedMotion() throws {
        let simulation = ConfirmationParticles()
        let size = CGSize(width: 330, height: 46)
        let forward = simulation.advance(.init(size: size, progress: 0.8))
        let returning = simulation.advance(.init(size: size, progress: 0.2, emitting: false))
        let reduced = simulation.advance(.init(size: size, progress: 0.2, reducedMotion: true))
        XCTAssertEqual(forward.count, 242)
        XCTAssertEqual(forward.sprites.count, ConfirmationParticles.instanceCount)
        XCTAssertTrue(forward.sprites.prefix(7680).contains { $0.alpha > 0 })
        XCTAssertFalse(forward.sprites.dropFirst(7680).contains { $0.alpha > 0 })
        XCTAssertTrue(returning.sprites.dropFirst(7680).contains { $0.alpha > 0 })
        XCTAssertTrue(reduced.sprites.allSatisfy { $0.alpha == 0 })
        XCTAssertEqual(reduced[0].w, 1)
        let index = try XCTUnwrap(returning.sprites.lastIndex { $0.alpha > 0 })
        let sprite = returning.sprites[index]
        XCTAssertEqual(returning.spriteBuffer.count, returning.sprites.count * 8)
        XCTAssertEqual(Array(returning.spriteBuffer.dropFirst(index * 8).prefix(5)), [sprite.x, sprite.y, sprite.radius, sprite.alpha, sprite.shade])
    }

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
