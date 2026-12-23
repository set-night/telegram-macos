import CLoomMedia
import Foundation
import LoomGLTF
import LoomModelPayload
import XCTest

final class ModelTextureTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let devkit = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: devkit.appendingPathComponent("media/fixtures/sample.\(name)"))
    }

    private func decode(_ data: Data) -> ModelPreviewPayload.Texture? {
        let media = loom_media_open([UInt8](data), data.count)
        guard media != 0 else { return nil }
        defer { loom_media_close(media) }
        let width = Int(loom_media_width(media)), height = Int(loom_media_height(media))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard loom_media_first_frame(media, &pixels, pixels.count) else { return nil }
        return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(pixels))
    }

    private func payload(_ picture: Data, limit: Int = 256) throws -> ModelPreviewPayload {
        let points: [Float] = [0, 0, 0, 1, 0, 0, 0, 1, 0]
        let buffer = Data(points.map(\.bitPattern).flatMap { bits in (0 ..< 4).map { UInt8(truncatingIfNeeded: bits >> ($0 * 8)) } })
        let model = Data(#"""
        {"asset":{"version":"2.0"},"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
        "meshes":[{"primitives":[{"attributes":{"POSITION":0},"material":0}]}],
        "materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}],"textures":[{"source":0}],
        "images":[{"uri":"data:image/png;base64,\#(picture.base64EncodedString())"}],
        "accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"}],"bufferViews":[{"buffer":0,"byteLength":36}],
        "buffers":[{"byteLength":36,"uri":"data:application/octet-stream;base64,\#(buffer.base64EncodedString())"}]}
        """#.utf8)
        var options = GLTFImportOptions.untrusted
        options.limits.maxTextureDimension = limit
        options.decodeTexture = decode
        return try GLTFImporter.payload(from: model, options: options)
    }

    func testModelsGetTheirPNGWebPAndJPEGTexturesFromLoomMedia() throws {
        let premultiplied: [UInt8] = [126, 64, 32, 127]
        for name in ["png", "webp", "jpg"] {
            for (limit, width, height) in [(256, 64, 48), (20, 20, 15)] {
                let model = try payload(fixture(name), limit: limit)
                let texture = try XCTUnwrap(model.textures.first, name)
                XCTAssertEqual(model.materials.map(\.texture), [0], name)
                XCTAssertEqual([texture.width, texture.height], [width, height], name)
                if name == "jpg" {
                    XCTAssertGreaterThan(Set(texture.pixels).count, 8)
                } else {
                    XCTAssertEqual(texture.pixels, Data((0 ..< width * height).flatMap { _ in premultiplied }), name)
                }
            }
        }
    }

    func testBrokenAndOversizedPicturesLeaveTheModelWithoutATexture() throws {
        let png = try fixture("png"), webp = try fixture("webp")
        let widest = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAIAAAAAABAQAAAABeMB3NAAAAEUlEQVR42mP4PwpGwSgYsQAAeaf8LkcVgn0AAAAASUVORK5CYII="))
        let tooWide = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAIAEAAAABAQAAAACx8nbzAAAAEUlEQVR42mP4PwpGwSgYuQAAduP9LdsYmasAAAAASUVORK5CYII="))
        XCTAssertEqual(try payload(widest).textures, [ModelPreviewPayload.Texture(width: 256, height: 1, pixels: Data(repeating: 255, count: 1024))])
        for (name, picture) in [("half a PNG", png.prefix(png.count / 2)), ("half a WebP", webp.prefix(webp.count / 2)), ("8193 pixels wide", tooWide)] {
            let model = try payload(picture)
            XCTAssertTrue(model.textures.isEmpty, name)
            XCTAssertEqual(model.materials.map(\.texture), [-1], name)
            XCTAssertEqual(model.meshes.first?.positions, [0, 0, 0, 1, 0, 0, 0, 1, 0], name)
        }
    }
}
