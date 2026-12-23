import XCTest
import Loom3D
import LoomModelPayload
@testable import LoomGLTF

final class DemoGLTFTests: XCTestCase {
    private func facePNG(in data: Data) throws -> Data {
        let container = try GLTFContainer(data, options: .plugin)
        let store = try GLTFStore(json: container.json, bin: container.bin, options: .plugin)
        let materials = try XCTUnwrap(container.json["materials"] as? [JObject])
        let face = try XCTUnwrap(materials.first { $0["name"] as? String == "face" })
        let surface = try XCTUnwrap(face["pbrMetallicRoughness"] as? JObject)
        XCTAssertEqual((surface["baseColorTexture"] as? JObject)?["index"] as? Int, 0)
        XCTAssertEqual((container.json["textures"] as? [JObject])?.first?["source"] as? Int, 0)
        let image = try XCTUnwrap((container.json["images"] as? [JObject])?.first)
        XCTAssertEqual(image["mimeType"] as? String, "image/png")
        let view = try J.requiredIndex(image, "bufferView", below: store.views.count, what: "robot face")
        return try store.viewBytes(view)
    }

    func testBothContainersEmbedTheSameRobotFace() throws {
        let png = try facePNG(in: DemoGLTF3D.glb())
        XCTAssertEqual(try facePNG(in: DemoGLTF3D.gltf()), png)
        guard png.count >= 24, png.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) else { return XCTFail("Missing PNG header") }
        XCTAssertEqual(GLTFBytes.u32(png, 16).byteSwapped, 256)
        XCTAssertEqual(GLTFBytes.u32(png, 20).byteSwapped, 128)
    }

    func testRobotRoundTripsUnderPluginLimits() throws {
        let glb = DemoGLTF3D.glb()
        XCTAssertTrue(GLTFImporter.isGLB(glb))
        XCTAssertEqual(glb, DemoGLTF3D.glb())
        let payload = try GLTFImporter.payload(from: glb, options: .plugin)
        XCTAssertEqual(payload.meshes.count, 5)
        XCTAssertEqual(payload.skeleton?.joints.count, 19)
        XCTAssertEqual(payload.animations.map(\.name), DemoGLTF3D.clipNames)
        let gltf = DemoGLTF3D.gltf()
        XCTAssertTrue(GLTFImporter.looksLikeJSON(gltf))
        let encoded = try GLTFImporter.encodedPayload(from: gltf, options: .plugin)
        XCTAssertEqual(try ModelPreviewPayload.decode(encoded, limits: .plugin), payload)
    }
}
