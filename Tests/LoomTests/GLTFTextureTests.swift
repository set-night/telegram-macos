import LoomGLTF
import LoomModelPayload
import XCTest

final class GLTFTextureTests: XCTestCase {
    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])

    private func words(_ values: [UInt32]) -> Data {
        Data(values.flatMap { value in (0 ..< 4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } })
    }

    private func model(_ picture: Data, glb: Bool) -> Data {
        let points: [Float] = [0, 0, 0, 1, 0, 0, 0, 1, 0]
        let buffer = words(points.map(\.bitPattern)) + picture
        let uri = glb ? "" : #","uri":"data:application/octet-stream;base64,\#(buffer.base64EncodedString())""#
        var json = Data(#"""
        {"asset":{"version":"2.0"},"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
        "meshes":[{"primitives":[{"attributes":{"POSITION":0},"material":0}]}],
        "materials":[{"pbrMetallicRoughness":{"baseColorFactor":[1,0,0,1],"baseColorTexture":{"index":0}}}],
        "textures":[{"source":0}],"images":[{"bufferView":1}],
        "accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"}],
        "bufferViews":[{"buffer":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":\#(picture.count)}],
        "buffers":[{"byteLength":\#(buffer.count)\#(uri)}]}
        """#.utf8)
        guard glb else { return json }
        json += Data(repeating: 0x20, count: (4 - json.count % 4) % 4)
        return words([0x4654_6C67, 2, UInt32(28 + json.count + buffer.count), UInt32(json.count), 0x4E4F_534A]) + json + words([UInt32(buffer.count), 0x004E_4942]) + buffer
    }

    private func texture(_ width: Int, _ height: Int, _ pixels: [UInt8]) -> ModelPreviewPayload.Texture {
        ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(pixels))
    }

    private func textures(_ picture: Data? = nil, limit: Int = 512, sourcePixels: Int = 64 << 20, glb: Bool = true, line: UInt = #line, decode: ((Data) -> ModelPreviewPayload.Texture?)?) throws -> [ModelPreviewPayload.Texture] {
        var options = GLTFImportOptions.plugin
        options.limits.maxTextureDimension = limit
        options.maxSourceImagePixels = sourcePixels
        options.decodeTexture = decode
        let payload = try GLTFImporter.payload(from: model(picture ?? png, glb: glb), options: options)
        XCTAssertEqual(payload.meshes.first?.positions, [0, 0, 0, 1, 0, 0, 0, 1, 0], line: line)
        XCTAssertEqual(payload.materials.map(\.texture), payload.textures.isEmpty ? [-1] : [0], line: line)
        return payload.textures
    }

    func testGLBAndGLTFTexturesComeFromTheDecoderOfTheHost() throws {
        let answer = texture(2, 1, [255, 0, 0, 255, 0, 0, 255, 255])
        for glb in [true, false] {
            var seen: [Data] = []
            XCTAssertEqual(try textures(glb: glb) { seen.append($0); return answer }, [answer])
            XCTAssertEqual(seen, [png])
            XCTAssertEqual(try textures(glb: glb, decode: nil), [])
        }
    }

    func testLargeTexturesAreAveragedDownToTheLimit() throws {
        let answer = texture(4, 2, [
            0, 0, 0, 0, 10, 20, 30, 40, 255, 255, 255, 255, 255, 255, 255, 255,
            20, 40, 60, 80, 30, 60, 90, 122, 255, 255, 255, 255, 255, 255, 255, 255,
        ])
        XCTAssertEqual(try textures(limit: 2) { _ in answer }, [texture(2, 1, [15, 30, 45, 61, 255, 255, 255, 255])])
        for (width, height, limit, size) in [(300, 100, 256, [256, 85]), (7, 4, 5, [5, 3]), (1, 100, 10, [1, 10]), (5, 7, 7, [5, 7])] {
            let plain = texture(width, height, Array(repeating: 200, count: width * height * 4))
            XCTAssertEqual(try textures(limit: limit) { _ in plain }, [texture(size[0], size[1], Array(repeating: 200, count: size[0] * size[1] * 4))])
        }
    }

    func testAnswersPastTheLimitsAndOtherFormatsLeaveTheModelWithItsColour() throws {
        for (width, height, count, kept) in [(3, 2, 24, 1), (3, 2, 23, 0), (3, 2, 28, 0), (0, 0, 0, 0), (-1, -6, 24, 0), (7, 1, 28, 0), (16384, 1, 65536, 1), (16385, 1, 65540, 0)] {
            let answer = texture(width, height, Array(repeating: 1, count: count))
            XCTAssertEqual(try textures(sourcePixels: width > 7 ? 64 << 20 : 6) { _ in answer }.count, kept, "\(width)×\(height) \(count)")
        }
        XCTAssertEqual(try textures { _ in nil }, [])
        XCTAssertEqual(try textures(Data("GIF89a".utf8) + Data(count: 10)) { _ in
            XCTFail("a GIF reached the decoder")
            return nil
        }, [])
    }
}
