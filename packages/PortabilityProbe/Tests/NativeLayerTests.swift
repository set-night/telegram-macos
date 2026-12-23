import Foundation
import InputDataUI
import LoomAppKit
import LoomCore
import LoomUI
import Metal
import PlatformMac
import QuartzCore
import SettingsState
import XCTest
@testable import LockdownDialogs

extension ConfirmationParticleRenderer: LoomMetalTrackRenderer {}

final class NativeLayerTests: XCTestCase {
    func testLayerSlotsWithoutAMetalDevice() throws {
        let track = LoomMetalTrack<ConfirmationParticleRenderer>(renderer: nil)
        var resized: CGSize?
        let base = track.trackSlot { resized = $0 }
        let overlay = try XCTUnwrap(track.overlaySlot { _ in }.layer as? CAMetalLayer)
        let icon = track.iconSlot { _ in }.layer
        let surface = try XCTUnwrap(base.layer.sublayers?.first as? CAMetalLayer)
        let size = CGSize(width: 192, height: 88)
        let runtime = LoomRuntime(document: Document(nodes: [Node(kind: .media)]))
        let space = try XCTUnwrap(PlatformColorSpace.sRGB.cgColorSpace)
        base.update(try XCTUnwrap(runtime.root), size: size, scale: 2, space: space, theme: .light)
        XCTAssertEqual(resized, size)
        base.layer.bounds = CGRect(origin: .zero, size: size)
        overlay.bounds = CGRect(x: 0, y: 0, width: 250, height: 120)
        track.update(icon: .empty, scale: 2)
        XCTAssertNotNil(icon.contents)
        XCTAssertEqual(icon.contentsScale, 2)
        XCTAssertFalse(surface.framebufferOnly)
        XCTAssertEqual(surface.drawableSize, CGSize(width: 384, height: 176))
        XCTAssertEqual(overlay.drawableSize, CGSize(width: 500, height: 240))
        for shown in [false, true] {
            track.setVisible(shown)
            XCTAssertEqual(surface.opacity, shown ? 1 : 0)
            XCTAssertEqual(overlay.opacity, surface.opacity)
        }
        XCTAssertFalse(track.draw([], size: size, scale: 2, background: PlatformColor(red: 0, green: 0, blue: 0), overflow: 24))
        XCTAssertFalse(track.freeze(scale: 2))
        XCTAssertTrue(surface.isHidden && overlay.isHidden)
        XCTAssertNil(base.layer.contents)
    }

    func testProxyPreviewOnlyResolvesCurrentImages() throws {
        let pixels = PlatformPixels(premultipliedRGBA: Data(count: 8 * 4 * 4))
        let image = try XCTUnwrap(PlatformImage(width: 8, height: 4, pixels: pixels)?.cgImage)
        var preview = ProxyPreview()
        let old = preview.image(for: "first")
        let current = preview.image(for: "second")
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
        XCTAssertEqual(source.imageSize(current, scale: 2), CGSize(width: 4, height: 2))
        var delivered: [String] = []
        for name in [old, current] {
            _ = source.loadImage(name, size: .zero, scale: 2) { value, _ in
                XCTAssertNotNil(value)
                delivered.append(name)
            }
        }
        XCTAssertEqual(delivered, [current])
        XCTAssertEqual(resolved, ["second"])
        _ = preview.image(for: "")
        XCTAssertNil(source.imageSize(current, scale: 2))
    }

    func testRealParticleRendererOffscreen() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("Metal device unavailable") }
        let renderer = try XCTUnwrap(ConfirmationParticleRenderer.shared)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 192, height: 88, mipmapped: false)
        descriptor.usage = .renderTarget
        let texture = try XCTUnwrap(renderer.device.makeTexture(descriptor: descriptor))
        let command = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let size = CGSize(width: 192, height: 40)
        let frame = ConfirmationParticles().advance(size: size, progress: 0.5, steps: 1)
        renderer.encode(frame, size: size, scale: 1, background: PlatformColor(red: 1, green: 1, blue: 1), texture: texture, command: command)
        command.commit()
        command.waitUntilCompleted()
        XCTAssertEqual(command.status, .completed)
        let image = try XCTUnwrap(renderer.snapshot(texture))
        let pixels = try XCTUnwrap(PlatformImage(image).pixels)
        XCTAssertTrue(pixels.premultipliedRGBA.contains { $0 != 0 })
    }
}
