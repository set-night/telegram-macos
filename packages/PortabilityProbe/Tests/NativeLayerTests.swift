#if os(macOS)
import Foundation
import LoomAppKit
import LoomCompiler
import LoomCore
import LoomTelegram
import LoomUI
import Metal
import PlatformMac
import XCTest
@testable import LockdownDialogs

extension ConfirmationParticleRenderer: LoomMetalTrackRenderer {}

final class NativeLayerTests: XCTestCase {
    func testSkinPixelsPreserveStraightAlphaAndRejectInvalidDimensions() throws {
        let bytes = Data([230, 85, 12, 64, 127, 30, 20, 0])
        let makeImage: (Int, Int, Data) -> LoomPixelImage? = PlatformImage.straightRGBA
        let image = try XCTUnwrap(makeImage(2, 1, bytes))
        XCTAssertEqual(image.alphaInfo, .last)
        XCTAssertEqual((image.dataProvider?.data).map { $0 as Data }, bytes)
        for (width, height) in [(0, 2), (-1, -2), (1, 1), (Int.max, 2), (2, Int.max)] {
            XCTAssertNil(PlatformImage.straightRGBA(width: width, height: height, bytes: bytes))
        }
    }

    func testHostedConfirmationLayersWithoutGPU() throws {
        let previous = LoomHostProfile.current
        LoomHostProfile.current = .telegram
        defer { LoomHostProfile.current = previous }
        var packages = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { packages.deleteLastPathComponent() }
        let url = packages.appendingPathComponent("InputDataUI/Sources/InputDataUI/Loom/alerts.lockdown_confirm.loom")
        let prelude = try LoomCompiler.PreparedPrelude(LoomPrelude.telegram)
        let compiled = try LoomScreenBuild.compile(file: url, prelude: prelude, libraries: LoomTelegramLibraries.registry())
        let document = try Document(data: XCTUnwrap(compiled.binary), limits: .bundled)
        XCTAssertTrue(Platform.current is MacPlatform)
        for theme in [LoomTheme.light, .dark] {
            let track = LoomMetalTrack<ConfirmationParticleRenderer>(renderer: nil)
            var resized: CGSize?
            let base = track.trackSlot { resized = $0 }
            let ash = track.overlaySlot { _ in }
            let icon = track.iconSlot { _ in }
            let slots = ["lockdownConfirm:particles": base, "lockdownConfirm:ash": ash, "lockdownConfirm:lock": icon]
            var context = LoomUIContext(theme: theme, localize: { $0 })
            context.libraries = LoomTelegramLibraries.registry()
            let view = LoomView(document: document, context: context, initialState: ["hasWarning": .bool(false)],
                                frame: CGRect(x: 0, y: 0, width: 370, height: 500),
                                layers: { slots[$0.style.image] }, trust: .app)
            view.updateNow()
            let slider = try XCTUnwrap(view.element(id: "slider"))
            let thumb = try XCTUnwrap(view.element(id: "thumb"))
            let start = view.rect(of: thumb).midX
            let size = view.rect(of: slider).size
            XCTAssertEqual(size, CGSize(width: 330, height: 46))
            XCTAssertEqual(resized, CGSize(width: 330, height: 94))
            for slot in slots.values { XCTAssertNotNil(slot.layer.superlayer) }
            let surface = try XCTUnwrap(base.layer.sublayers?.first)
            track.update(icon: .empty, scale: 2)
            XCTAssertNotNil(icon.layer.contents)
            XCTAssertEqual(icon.layer.contentsScale, 2)
            XCTAssertEqual(surface.frame, base.layer.bounds)
            XCTAssertEqual(ash.layer.contentsScale, 2)
            for visible in [false, true] {
                track.setVisible(visible)
                XCTAssertEqual(surface.opacity, visible ? 1 : 0)
                XCTAssertEqual(ash.layer.opacity, surface.opacity)
            }
            let frame = ConfirmationParticles().advance(.init(size: size, progress: 0.5))
            XCTAssertFalse(track.draw(frame, size: size, scale: 2, background: PlatformColor(red: 0, green: 0, blue: 0),
                                      overflow: ConfirmationParticles.overflow))
            XCTAssertTrue(view.handle("sliderShown", [.double(0.5)]))
            view.updateNow()
            let moved = try XCTUnwrap(view.element(id: "thumb"))
            XCTAssertEqual(view.rect(of: moved).midX - start, 142, accuracy: 0.5)
            XCTAssertFalse(track.freeze(scale: 2))
            XCTAssertTrue(surface.isHidden && ash.layer.isHidden)
            XCTAssertNil(base.layer.contents)
            var changes = 0
            let observation = view.observeLayout { changes += 1 }
            view.setFrameSize(CGSize(width: 372, height: 500))
            XCTAssertGreaterThan(changes, 0)
            observation.cancel()
            let before = changes
            view.setFrameSize(CGSize(width: 374, height: 500))
            XCTAssertEqual(changes, before)
        }
    }

    func testMetalCommandAndSnapshot() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("Metal device unavailable") }
        let renderer = try XCTUnwrap(ConfirmationParticleRenderer.shared)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 330, height: 94, mipmapped: false)
        descriptor.usage = .renderTarget
        let texture = try XCTUnwrap(renderer.device.makeTexture(descriptor: descriptor))
        let size = CGSize(width: 330, height: 46)
        let simulation = ConfirmationParticles()
        for reduced in [false, true] {
            let command = try XCTUnwrap(renderer.queue.makeCommandBuffer())
            let frame = simulation.advance(.init(size: size, progress: 0.5, reducedMotion: reduced))
            renderer.encode(frame, size: size, scale: 1, background: PlatformColor(red: 1, green: 1, blue: 1),
                            texture: texture, command: command, drawsTrack: false, drawsAsh: true)
            command.commit()
            command.waitUntilCompleted()
            XCTAssertEqual(command.status, .completed)
            let image = try XCTUnwrap(renderer.snapshot(texture))
            let pixels = try XCTUnwrap(PlatformImage(image).pixels)
            XCTAssertEqual(pixels.premultipliedRGBA.contains { $0 != 0 }, !reduced)
        }
    }
}
#endif
