import CLoomMedia
import Foundation
import LoomGLTF
import LoomModelPayload
import XCTest

final class ModelTextureTests: XCTestCase {
    private var decoded = 0

    private func options(maxDimension: Int = 64) -> GLTFImportOptions {
        var options = GLTFImportOptions.untrusted
        options.limits.maxTextureDimension = maxDimension
        options.textureDecoder = .stills { [unowned self] data in
            self.decoded += 1
            let media = loom_media_open([UInt8](data), data.count)
            guard media != 0 else { return nil }
            defer { loom_media_close(media) }
            let width = Int(loom_media_width(media)), height = Int(loom_media_height(media))
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            guard loom_media_first_frame(media, &pixels, pixels.count) else { return nil }
            return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(pixels))
        }
        return options
    }

    private func fixture(_ name: String) throws -> Data {
        let devkit = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: devkit.appendingPathComponent("media/fixtures/sample.\(name)"))
    }

    private func words(_ values: [UInt32]) -> Data {
        Data(values.flatMap { value in (0 ..< 4).map { UInt8(value >> ($0 * 8) & 255) } })
    }

    private func document(_ picture: Data?, embedded: Bool) throws -> (json: Data, bin: Data) {
        let bin = words([0, 0, 0, 1, 0, 0, 0, 1, 0].map { Float($0).bitPattern } + [0, 0, 1, 0, 0, 1].map { Float($0).bitPattern })
        var views = [["buffer": 0, "byteOffset": 0, "byteLength": 36], ["buffer": 0, "byteOffset": 36, "byteLength": 24]]
        var root: [String: Any] = [
            "asset": ["version": "2.0"], "scenes": [["nodes": [0]]], "nodes": [["mesh": 0]],
            "meshes": [["primitives": [["attributes": ["POSITION": 0, "TEXCOORD_0": 1], "material": 0]]]],
            "accessors": [["bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3"], ["bufferView": 1, "componentType": 5126, "count": 3, "type": "VEC2"]],
            "materials": [["pbrMetallicRoughness": ["baseColorFactor": [0, 1, 0, 1]]]],
        ]
        var bytes = bin
        if let picture {
            root["materials"] = [["pbrMetallicRoughness": ["baseColorFactor": [0, 1, 0, 1], "baseColorTexture": ["index": 0]]]]
            root["textures"] = [["source": 0]]
            if embedded {
                views.append(["buffer": 0, "byteOffset": bin.count, "byteLength": picture.count])
                root["images"] = [["bufferView": 2]]
                bytes += picture + Data(count: (4 - picture.count % 4) % 4)
            } else {
                root["images"] = [["uri": "data:image/png;base64," + picture.base64EncodedString()]]
            }
        }
        root["bufferViews"] = views
        var buffer: [String: Any] = ["byteLength": bytes.count]
        if !embedded { buffer["uri"] = "data:application/octet-stream;base64," + bytes.base64EncodedString() }
        root["buffers"] = [buffer]
        return (try JSONSerialization.data(withJSONObject: root), bytes)
    }

    private func glb(_ picture: Data?) throws -> Data {
        var (json, bin) = try document(picture, embedded: true)
        json += Data(repeating: 0x20, count: (4 - json.count % 4) % 4)
        return words([0x4654_6C67, 2, UInt32(28 + json.count + bin.count), UInt32(json.count), 0x4E4F_534A]) + json + words([UInt32(bin.count), 0x004E_4942]) + bin
    }

    private func assertPlain(_ picture: Data?, decoded expected: Int, _ message: String, line: UInt = #line) throws {
        decoded = 0
        let payload = try GLTFImporter.payload(from: glb(picture), options: options())
        XCTAssertTrue(payload.textures.isEmpty, message, line: line)
        XCTAssertEqual(payload.materials.map(\.texture), [-1], message, line: line)
        XCTAssertEqual(payload.materials.first?.color.y ?? 0, 1, accuracy: 1e-4, message, line: line)
        XCTAssertEqual(payload.meshes.first?.positions, [0, 0, 0, 1, 0, 0, 0, 1, 0], message, line: line)
        XCTAssertEqual(decoded, expected, message, line: line)
    }

    func testLoomMediaDecodesPNGJPEGAndWebPTextures() throws {
        var textures: [String: ModelPreviewPayload.Texture] = [:]
        for name in ["png", "jpg", "webp"] {
            let picture = try fixture(name)
            let binary = try GLTFImporter.payload(from: glb(picture), options: options())
            let text = try GLTFImporter.payload(from: document(picture, embedded: false).json, options: options())
            XCTAssertEqual(binary, text, name)
            XCTAssertEqual(binary.materials.map(\.texture), [0], name)
            let texture = try XCTUnwrap(binary.textures.first, name)
            XCTAssertEqual([texture.width, texture.height], [64, 48], name)
            textures[name] = texture
            let small = try XCTUnwrap(GLTFImporter.payload(from: glb(picture), options: options(maxDimension: 20)).textures.first, name)
            XCTAssertEqual([small.width, small.height, small.pixels.count], [20, 15, 1200], name)
        }
        let premultiplied: [UInt8] = [126, 64, 32, 127]
        XCTAssertEqual(textures["png"]?.pixels, Data((0 ..< 64 * 48).flatMap { _ in premultiplied }))
        XCTAssertEqual(textures["webp"], textures["png"])
        XCTAssertGreaterThan(Set(try XCTUnwrap(textures["jpg"]).pixels).count, 8)
    }

    func testBrokenOversizedAndForeignPicturesLeaveTheModelWithItsColour() throws {
        let png = try fixture("png"), webp = try fixture("webp"), jpeg = try fixture("jpg")
        try assertPlain(nil, decoded: 0, "no picture")
        try assertPlain(png.prefix(png.count / 2), decoded: 1, "half a PNG")
        try assertPlain(webp.prefix(webp.count / 2), decoded: 1, "half a WebP")
        try assertPlain(jpeg.prefix(20), decoded: 0, "the start of a JPEG")
        var wide = png
        wide.replaceSubrange(16 ..< 24, with: [0, 0, 0x40, 1, 0, 0, 0, 1])
        try assertPlain(wide, decoded: 0, "16385 pixels wide")
        wide.replaceSubrange(16 ..< 24, with: [0, 0, 0x20, 1, 0, 0, 0x20, 0])
        try assertPlain(wide, decoded: 0, "8193×8192 pixels")
        try assertPlain(fixture("gif"), decoded: 0, "GIF")
        try assertPlain(fixture("mp4"), decoded: 0, "video")
    }

    func testCameraOrientationDoesNotTurnATexture() throws {
        let upright = try fixture("jpg")
        let tiff: [UInt8] = [0x4D, 0x4D, 0, 42, 0, 0, 0, 8, 0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, 6, 0, 0, 0, 0, 0, 0]
        let body = Array("Exif".utf8) + [0, 0] + tiff
        let turned = upright.prefix(2) + Data([0xFF, 0xE1, 0, UInt8(body.count + 2)] + body) + upright.dropFirst(2)
        let media = loom_media_open([UInt8](turned), turned.count)
        XCTAssertEqual([loom_media_width(media), loom_media_height(media)], [48, 64])
        loom_media_close(media)
        XCTAssertEqual(try GLTFImporter.payload(from: glb(turned), options: options()).textures,
                       try GLTFImporter.payload(from: glb(upright), options: options()).textures)
    }
}
