import CoreGraphics
import ImageIO
import Loom3D
import LoomGLTF
import LoomModelPayload
import XCTest

final class GLTFImageIOTests: XCTestCase {
    private func picture(width: Int, height: Int, type: String, properties: [CFString: Any] = [:]) throws -> Data {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0, green: 0.5, blue: 0.25, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data as CFMutableData, type as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func model(_ picture: Data) -> Data {
        var w = GLTFWriter()
        let position = w.floats([0, 0, 0, 1, 0, 0, 0, 1, 0], type: "VEC3", minMax: true)
        let uv = w.floats([0, 0, 1, 0, 0, 1], type: "VEC2")
        w.meshes = [["primitives": [["attributes": ["POSITION": position, "TEXCOORD_0": uv], "material": 0]]]]
        w.nodes = [["mesh": 0]]
        w.sceneNodes = [0]
        let texture = w.image(png: picture)
        w.materials = [["pbrMetallicRoughness": ["baseColorTexture": ["index": texture], "metallicRoughnessTexture": ["index": texture]]]]
        return w.glb()
    }

    func testDefaultOptionsDecodeTexturesWithImageIO() throws {
        let demo = try XCTUnwrap(GLTFImporter.payload(from: DemoGLTF3D.glb()).textures.first)
        XCTAssertEqual([demo.width, demo.height], [256, 128])
        var small = GLTFImportOptions.plugin
        small.limits.maxTextureDimension = 64
        XCTAssertEqual(try GLTFImporter.payload(from: DemoGLTF3D.glb(), options: small).textures.first?.width, 64)
        let atlas = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD0In+KAAAADklEQVR4nGP4z8AAQv8BD/kD/YURmXYAAAAASUVORK5CYII="))
        XCTAssertEqual(try GLTFImporter.payload(from: model(atlas)).textures.map(\.width), [2])
        for type in ["public.png", "public.jpeg"] {
            let payload = try GLTFImporter.payload(from: model(picture(width: 512, height: 256, type: type)), options: .plugin)
            let texture = try XCTUnwrap(payload.textures.first)
            XCTAssertEqual([texture.width, texture.height], [512, 256], type)
            XCTAssertEqual(payload.materials[0].roughness, 128.0 / 255, accuracy: 0.02, type)
            XCTAssertEqual(payload.materials[0].metalness, 64.0 / 255, accuracy: 0.02, type)
        }
    }

    func testImageIOKeepsTheSourceLimitsAndTheStoredOrientation() throws {
        var options = GLTFImportOptions.plugin
        options.limits.maxTextureDimension = 256
        let turned = try picture(width: 512, height: 256, type: "public.jpeg", properties: [kCGImagePropertyOrientation: 6])
        let texture = try XCTUnwrap(GLTFImporter.payload(from: model(turned), options: options).textures.first)
        XCTAssertEqual([texture.width, texture.height], [256, 128])
        options.maxSourceImagePixels = 512 * 256 - 1
        XCTAssertTrue(try GLTFImporter.payload(from: model(turned), options: options).textures.isEmpty)
        XCTAssertTrue(try GLTFImporter.payload(from: model(picture(width: 4, height: 4, type: "com.compuserve.gif"))).textures.isEmpty)
        XCTAssertTrue(try GLTFImporter.payload(from: model(picture(width: 16385, height: 1, type: "public.png"))).textures.isEmpty)
    }
}
