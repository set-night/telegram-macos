import XCTest
import Loom3D
import LoomModelPayload
@testable import LoomGLTF

final class GLTFTextureTests: XCTestCase {
    private final class Log {
        var pictures: [Data] = []
    }

    private let checker: [UInt8] = [
        255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255,
        255, 255, 0, 255, 0, 255, 255, 255, 255, 0, 255, 255,
    ]

    private func quad() -> GLTFWriter {
        var w = GLTFWriter()
        let position = w.floats([0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 1, 0], type: "VEC3", minMax: true)
        let uv = w.floats([0, 0, 1, 0, 0, 1, 1, 1], type: "VEC2")
        let indices = w.uint16([0, 1, 2, 2, 1, 3], type: "SCALAR")
        w.meshes = [["primitives": [["attributes": ["POSITION": position, "TEXCOORD_0": uv], "indices": indices, "material": 0]]]]
        w.nodes = [["mesh": 0]]
        w.sceneNodes = [0]
        w.materials = [["pbrMetallicRoughness": ["baseColorFactor": [1, 0, 0, 1]]]]
        return w
    }

    private func textured(_ picture: Data) -> GLTFWriter {
        var w = quad()
        _ = w.image(png: picture)
        w.materials = [["pbrMetallicRoughness": ["baseColorFactor": [1, 0, 0, 1], "baseColorTexture": ["index": 0]]]]
        return w
    }

    private func importing(_ base: GLTFImportOptions = .plugin, log: Log, decode: @escaping (Data) -> ModelPreviewPayload.Texture? = StoredPNG.decode) -> GLTFImportOptions {
        var options = base
        options.textureDecoder = .stills {
            log.pictures.append($0)
            return decode($0)
        }
        return options
    }

    private func assertPlain(_ payload: ModelPreviewPayload, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(payload.textures.isEmpty, message, line: line)
        XCTAssertEqual(payload.materials.map(\.texture), [-1], message, line: line)
        XCTAssertEqual(payload.materials.first?.color.x ?? 0, 1, accuracy: 1e-4, message, line: line)
        XCTAssertEqual(payload.materials.first?.color.y ?? 1, 0, accuracy: 1e-4, message, line: line)
        XCTAssertEqual(payload.meshes.first?.indices, [0, 1, 2, 2, 1, 3], message, line: line)
        XCTAssertNoThrow(try ModelPreviewPayload.decode(payload.encoded(), limits: .plugin), message, line: line)
    }

    private func png(width: Int, height: Int) -> Data {
        var data = StoredPNG.encode(width: 3, height: 2, pixels: checker)
        for (offset, value) in [(16, width), (20, height)] {
            for byte in 0 ..< 4 { data[offset + byte] = UInt8(value >> (24 - byte * 8) & 255) }
        }
        return data
    }

    private func jpeg(width: Int, height: Int, frame: UInt8 = 0xC0) -> Data {
        var bytes: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 1, 2, 0xFF, 0xE1, 0, 10]
        bytes += Array("Exif".utf8) + [0, 0, 7, 7]
        bytes += [0xFF, 0xFF, 0xFF, 0xC4, 0, 5, 9, 9, 9, 0xFF, 0x01]
        bytes += [0xFF, frame, 0, 11, 8, UInt8(height >> 8), UInt8(height & 255), UInt8(width >> 8), UInt8(width & 255), 1, 1, 0x11, 0]
        bytes += [0xFF, 0xE1, 0, 10] + Array("Exif".utf8) + [0, 0, 8, 8]
        bytes += [0xFF, 0xDA, 0, 2, 0xFF, 0xE1, 0, 10] + Array("Exif".utf8) + [0xFF, 0xD9]
        return Data(bytes)
    }

    private func webp(_ kind: String, _ body: [UInt8]) -> Data {
        Data(Array("RIFF".utf8) + [0, 0, 0, 0] + Array("WEBP\(kind)".utf8) + [UInt8(body.count), 0, 0, 0] + body)
    }

    func testPicturesOfEveryKindOfReferenceReachThePayload() throws {
        let picture = StoredPNG.encode(width: 3, height: 2, pixels: checker)
        let embedded = textured(picture)
        var linked = embedded
        linked.images = [["uri": "data:image/png;base64," + picture.base64EncodedString()]]
        var external = embedded
        external.images = [["uri": "skin.png"]]
        for (name, model) in [("GLB", embedded.glb()), ("glTF", embedded.gltf()), ("data URI", linked.gltf()), ("file", external.glb())] {
            var options = importing(log: Log())
            options.resolveURI = { $0 == "skin.png" ? picture : nil }
            let payload = try GLTFImporter.payload(from: model, options: options)
            XCTAssertEqual(payload.textures, [ModelPreviewPayload.Texture(width: 3, height: 2, pixels: Data(checker))], name)
            XCTAssertEqual(payload.materials.map(\.texture), [0], name)
            XCTAssertEqual(try ModelPreviewPayload.decode(payload.encoded(), limits: .plugin), payload, name)
        }
    }

    func testModelsWithoutPicturesOrWithoutADecoderKeepTheirColour() throws {
        let log = Log()
        assertPlain(try GLTFImporter.payload(from: quad().glb(), options: importing(log: log)))
        XCTAssertTrue(log.pictures.isEmpty)
        var blind = GLTFImportOptions.plugin
        blind.textureDecoder = nil
        assertPlain(try GLTFImporter.payload(from: textured(StoredPNG.encode(width: 3, height: 2, pixels: checker)).glb(), options: blind))
    }

    func testTruncatedPicturesLeaveTheModelWithItsColour() throws {
        let picture = StoredPNG.encode(width: 3, height: 2, pixels: checker)
        for count in 12 ..< picture.count {
            let log = Log()
            assertPlain(try GLTFImporter.payload(from: textured(picture.prefix(count)).glb(), options: importing(log: log)), "\(count)")
            XCTAssertEqual(log.pictures.count, count < 24 ? 0 : 1, "\(count)")
        }
    }

    func testPicturesPastTheSourceLimitsNeverReachTheDecoder() throws {
        let refused = [(16385, 1), (1, 16385), (8193, 8192), (0, 4), (4, 0), (0xFFFF_FFFF, 0xFFFF_FFFF)]
        for (width, height) in refused {
            let log = Log()
            assertPlain(try GLTFImporter.payload(from: textured(png(width: width, height: height)).glb(), options: importing(log: log)), "\(width)×\(height)")
            XCTAssertTrue(log.pictures.isEmpty, "\(width)×\(height)")
        }
        for (width, height) in [(16384, 1), (1, 16384), (8192, 8192)] {
            let log = Log()
            assertPlain(try GLTFImporter.payload(from: textured(png(width: width, height: height)).glb(), options: importing(log: log)))
            XCTAssertEqual(log.pictures.count, 1, "\(width)×\(height)")
        }
        for (pixels, count) in [(5, 0), (6, 1)] {
            var options = importing(log: Log())
            options.maxSourceImagePixels = pixels
            XCTAssertEqual(try GLTFImporter.payload(from: textured(png(width: 3, height: 2)).glb(), options: options).textures.count, count)
        }
    }

    func testOnlyPNGJPEGAndWebPReachTheDecoder() throws {
        let pictures: [(Data, Int)] = [
            (png(width: 7, height: 5), 1), (jpeg(width: 7, height: 5), 1), (webp("VP8L", [0x2F, 6, 0, 1, 0]), 1),
            (Data("GIF89a".utf8) + Data([7, 0, 5, 0, 0, 0, 0, 0]), 0), (Data("BM".utf8) + Data(count: 40), 0),
            (Data([0, 0, 0, 24]) + Data("ftypmp42".utf8) + Data(count: 20), 0), (Data([0x1F, 0x8B]) + Data(count: 20), 0),
        ]
        for (index, (picture, count)) in pictures.enumerated() {
            let log = Log()
            let options = importing(log: log) { _ in ModelPreviewPayload.Texture(width: 7, height: 5, pixels: Data(count: 140)) }
            XCTAssertEqual(try GLTFImporter.payload(from: textured(picture).glb(), options: options).textures.count, count, "\(index)")
            XCTAssertEqual(log.pictures.count, count, "\(index)")
        }
    }

    func testLargePicturesAreAveragedDownToTheTextureLimit() throws {
        let pixels: [UInt8] = [
            0, 0, 0, 0, 10, 20, 30, 40, 255, 255, 255, 255, 255, 255, 255, 255,
            20, 40, 60, 80, 30, 60, 90, 122, 255, 255, 255, 255, 255, 255, 255, 255,
        ]
        var options = GLTFImportOptions.plugin.readingStoredPNG
        options.limits.maxTextureDimension = 2
        let small = try GLTFImporter.payload(from: textured(StoredPNG.encode(width: 4, height: 2, pixels: pixels)).glb(), options: options)
        XCTAssertEqual(small.textures, [ModelPreviewPayload.Texture(width: 2, height: 1, pixels: Data([15, 30, 45, 61, 255, 255, 255, 255]))])
        for (width, height, limit, expected) in [(300, 100, 256, [256, 85]), (1, 100, 10, [1, 10]), (100, 1, 10, [10, 1]), (5, 7, 7, [5, 7]), (7, 4, 5, [5, 3])] {
            options.limits.maxTextureDimension = limit
            let picture = StoredPNG.encode(width: width, height: height, pixels: Array(repeating: 200, count: width * height * 4))
            let texture = try XCTUnwrap(GLTFImporter.payload(from: textured(picture).glb(), options: options).textures.first)
            XCTAssertEqual([texture.width, texture.height], expected, "\(width)×\(height)")
            XCTAssertEqual(texture.pixels, Data(repeating: 200, count: expected[0] * expected[1] * 4), "\(width)×\(height)")
        }
    }

    func testAnswersThatBreakTheRequestAreDropped() throws {
        let picture = textured(png(width: 3, height: 2)).glb()
        for (width, height, count) in [(2, 3, 24), (3, 2, 23), (3, 2, 25), (3, 2, 0), (30, 20, 2400)] {
            let answer = ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(count: count))
            for limit in [2, 64] {
                var options = importing(log: Log()) { _ in answer }
                options.limits.maxTextureDimension = limit
                assertPlain(try GLTFImporter.payload(from: picture, options: options), "\(width)×\(height) \(count)")
            }
        }
        for (width, height, count, kept) in [(8, 8, 256, 1), (9, 8, 288, 0), (8, 9, 288, 0), (0, 0, 0, 0), (-2, -2, 16, 0), (8, 8, 252, 0), (8, 8, 224, 0)] {
            var options = GLTFImportOptions.plugin
            options.limits.maxTextureDimension = 8
            options.textureDecoder = GLTFTextureDecoder { request in
                XCTAssertEqual([request.maxDimension, request.maxSourcePixels], [8, 64 << 20])
                return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(count: count))
            }
            XCTAssertEqual(try GLTFImporter.payload(from: picture, options: options).textures.count, kept, "\(width)×\(height) \(count)")
        }
    }

    func testCountAndByteLimitsStopFurtherPictures() throws {
        var w = quad()
        for shade in 0 ..< 3 { _ = w.image(png: StoredPNG.encode(width: 2, height: 2, pixels: Array(repeating: UInt8(shade), count: 16))) }
        w.materials = [0, 1, 2, 0].map { ["pbrMetallicRoughness": ["baseColorTexture": ["index": $0]]] }
        let primitive = try XCTUnwrap((w.meshes[0]["primitives"] as? [[String: Any]])?.first)
        w.meshes[0]["primitives"] = w.materials.indices.map { index in primitive.merging(["material": index]) { $1 } }
        for (textures, bytes, imageBytes, expected, decoded) in [
            (3, 48, 4096, [0, 1, 2, 0], 3), (2, 48, 4096, [0, 1, -1, 0], 2), (3, 47, 4096, [0, 1, -1, 0], 3), (3, 48, 60, [-1, -1, -1, -1], 0),
        ] as [(Int, Int, Int, [Int32], Int)] {
            let log = Log()
            var options = importing(log: log)
            options.limits.maxTextures = textures
            options.limits.maxTextureBytes = bytes
            options.maxImageBytes = imageBytes
            let payload = try GLTFImporter.payload(from: w.glb(), options: options)
            XCTAssertEqual(payload.materials.map(\.texture), expected)
            XCTAssertEqual(log.pictures.count, decoded)
        }
    }

    func testHeadersNameTheSizeOfEachFormat() throws {
        let pictures: [(String, Data, Int, Int)] = [
            ("PNG", png(width: 70000, height: 5), 70000, 5),
            ("baseline JPEG", jpeg(width: 1027, height: 513), 1027, 513),
            ("progressive JPEG", jpeg(width: 40, height: 65535, frame: 0xC2), 40, 65535),
            ("lossy WebP", webp("VP8 ", [0, 0, 0, 0x9D, 1, 0x2A, 0x02, 0x41, 0x03, 0x80]), 258, 3),
            ("lossless WebP", webp("VP8L", [0x2F, 0xFF, 0xFF, 0xFF, 0x0F]), 16384, 16384),
            ("small lossless WebP", webp("VP8L", [0x2F, 6, 0, 1, 0]), 7, 5),
            ("extended WebP", webp("VP8X", [0, 0, 0, 0, 1, 0, 1, 2, 0, 0]), 65538, 3),
        ]
        for (name, picture, width, height) in pictures {
            let header = try XCTUnwrap(GLTFImageHeader(picture), name)
            XCTAssertEqual([header.width, header.height], [width, height], name)
            let framed = (Data([9, 9, 9]) + picture)[3...]
            XCTAssertEqual(GLTFImageHeader(framed), header, name)
            for count in 0 ..< picture.count {
                let short = GLTFImageHeader(picture.prefix(count))
                XCTAssertTrue(short == nil || [short?.width, short?.height] == [width, height], "\(name) \(count)")
            }
        }
        for frame: UInt8 in [0xC4, 0xC8, 0xCC] { XCTAssertNil(GLTFImageHeader(jpeg(width: 4, height: 4, frame: frame))) }
        XCTAssertNil(GLTFImageHeader(Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 1, 0xFF, 0xC0, 0, 11, 8, 0, 4, 0, 4])))
        var renamed = png(width: 3, height: 2)
        renamed[12] = 0x4A
        XCTAssertNil(GLTFImageHeader(renamed))
        XCTAssertNil(GLTFImageHeader(webp("VP8Z", [0, 0, 0, 0, 1, 0, 1, 2, 0, 0])))
    }

    func testDecodersSeeJPEGPicturesWithoutTheirOrientation() throws {
        let picture = jpeg(width: 7, height: 5)
        let log = Log()
        let options = importing(log: log) { _ in nil }
        assertPlain(try GLTFImporter.payload(from: textured(picture).glb(), options: options))
        let seen = try XCTUnwrap(log.pictures.first)
        XCTAssertEqual(seen.count, picture.count)
        let changed = picture.indices.filter { picture[$0] != seen[$0] }
        let marks = picture.indices.filter { picture[$0...].starts(with: Array("Exif".utf8)) }
        XCTAssertEqual(marks.count, 3)
        XCTAssertEqual(changed, Array(marks.prefix(2)))
        XCTAssertTrue(changed.allSatisfy { seen[$0] == 0 })
        let framed = (Data([9, 9, 9]) + picture)[3...]
        XCTAssertEqual(try XCTUnwrap(GLTFImageHeader(framed)).withoutOrientation(framed), seen)
    }

    func testMutatedHeadersNeverCrash() {
        let seeds = [png(width: 3, height: 2), jpeg(width: 7, height: 5), webp("VP8 ", [0, 0, 0, 0x9D, 1, 0x2A, 4, 0, 3, 0]), webp("VP8L", [0x2F, 6, 0, 1, 0]), webp("VP8X", Array(repeating: 0, count: 10))]
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next(_ bound: Int) -> Int {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Int(state % UInt64(bound))
        }
        let request = GLTFTextureRequest(data: Data(), maxDimension: 4, maxSourcePixels: 64 << 20)
        var read = 0
        for round in 0 ..< 4000 {
            var bytes = [UInt8](seeds[round % seeds.count])
            for _ in 0 ... next(4) { bytes[next(bytes.count)] = next(3) == 0 ? 0xFF : UInt8(next(256)) }
            let picture = Data(bytes.prefix(1 + next(bytes.count + bytes.count / 2)))
            guard let header = GLTFImageHeader(picture) else { continue }
            read += 1
            XCTAssertEqual(header.withoutOrientation(picture).count, picture.count)
            guard request.admits(width: header.width, height: header.height) else { continue }
            let size = request.fitted(width: header.width, height: header.height)
            XCTAssertTrue((1 ... 4).contains(size.width) && (1 ... 4).contains(size.height), "\(header)")
        }
        XCTAssertGreaterThan(read, 400)
    }
}
