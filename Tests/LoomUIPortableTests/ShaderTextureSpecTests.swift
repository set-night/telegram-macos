import XCTest
@testable import LoomCore
@testable import LoomUI

final class ShaderTextureSpecTests: XCTestCase {
    private func spec(_ fields: [String: Value]) -> LoomShaderTextureSpec? { LoomShaderTextureSpec(.record(LoomRecord(fields))) }

    func testReadsEachSource() {
        XCTAssertEqual(spec(["asset": .string("ramp")])?.source, .asset("ramp"))
        XCTAssertEqual(spec(["element": .string("card")])?.source, .element("card"))
        XCTAssertEqual(spec(["noise": .int(7), "width": .int(4), "height": .double(2)])?.source, .noise(7, 4, 2))
        XCTAssertEqual(spec(["values": .list([.double(0.5), .int(2)]), "width": .int(2), "height": .int(1)])?.source, .values([0.5, 2], 2, 1))
        guard case let .glyphs(atlas)? = spec(["glyphs": .string("1121"), "size": .int(32)])?.source else { return XCTFail() }
        XCTAssertEqual(atlas.glyphs, ["1", "2"])
        XCTAssertEqual(atlas.font.size, 32)
        XCTAssertFalse(atlas.outline)
        XCTAssertNil(LoomShaderTextureSpec(.string("ramp")))
    }

    func testASpecNamesOneSource() {
        XCTAssertNil(spec([:]))
        XCTAssertNil(spec(["asset": .string("a"), "element": .string("b")]))
        XCTAssertNil(spec(["asset": .string("a"), "noise": .int(1), "width": .int(2), "height": .int(2)]))
        XCTAssertNil(spec(["glyphs": .string("12"), "asset": .string("x")]))
        XCTAssertNil(spec(["glyphs": .string("12"), "grid": .list([.int(2), .int(1)])]))
        XCTAssertNil(spec(["values": .list([.double(1)]), "width": .int(1), "height": .int(1), "asset": .string("x")]))
        XCTAssertNil(spec(["asset": .string("")]))
        XCTAssertNotNil(spec(["asset": .string(String(repeating: "a", count: 200))]))
        XCTAssertNil(spec(["asset": .string(String(repeating: "a", count: 201))]))
        XCTAssertNil(spec(["element": .string(String(repeating: "a", count: 201))]))
    }

    func testSizesStayInsideTheLimits() {
        for side in [0.0, -1, 2049, .infinity, .nan, 12.5] {
            XCTAssertNil(spec(["noise": .int(5), "width": .double(side), "height": .int(10)]))
            XCTAssertNil(spec(["noise": .int(5), "width": .int(10), "height": .double(side)]))
        }
        XCTAssertFalse(LoomShaderTextureSpec.valid(2048, 2048))
        XCTAssertTrue(LoomShaderTextureSpec.valid(2048, 512))
        XCTAssertNil(spec(["noise": .int(-1), "width": .int(2), "height": .int(2)]))
        XCTAssertNil(spec(["values": .list([.double(0.5)]), "width": .int(2), "height": .int(1)]))
        XCTAssertNil(spec(["values": .list([.string("a"), .int(1)]), "width": .int(2), "height": .int(1)]))
        XCTAssertNil(spec(["values": .list([.double(.infinity)]), "width": .int(1), "height": .int(1)]))
        let many = Value.list(Array(repeating: .int(0), count: 65_792))
        XCTAssertNil(spec(["values": many, "width": .int(257), "height": .int(256)]))
        XCTAssertNil(spec(["glyphs": .string("")]))
        XCTAssertNil(spec(["glyphs": .string("12"), "size": .int(900)]))
        XCTAssertNil(spec(["glyphs": .string("12"), "colour": .string("red")]))
        XCTAssertNil(spec(["glyphs": .string(String((0..<300).compactMap { UnicodeScalar(0x4E00 + $0).map(Character.init) }))]))
    }

    func testWrapFilterAndGrid() {
        let plain = spec(["asset": .string("a")])
        XCTAssertEqual(plain?.wrap, .clamp)
        XCTAssertEqual(plain?.filter, .linear)
        XCTAssertEqual(plain?.mipmapped, false)
        XCTAssertEqual([plain?.columns, plain?.rows], [1, 1])
        let wraps: [String: LoomShaderTextureSpec.Wrap] = ["clamp": .clamp, "repeat": .repeat, "mirror": .mirror, "zero": .zero]
        for (name, wrap) in wraps { XCTAssertEqual(spec(["asset": .string("a"), "wrap": .string(name)])?.wrap, wrap) }
        XCTAssertNil(spec(["asset": .string("a"), "wrap": .string("tile")]))
        XCTAssertEqual(spec(["asset": .string("a"), "filter": .string("nearest")])?.filter, .nearest)
        XCTAssertNil(spec(["asset": .string("a"), "filter": .string("cubic")]))
        let smooth = spec(["element": .string("a"), "filter": .string("trilinear")])
        XCTAssertEqual(smooth?.mipmapped, true)
        XCTAssertEqual(smooth?.filter, .linear)
        XCTAssertNil(spec(["noise": .int(1), "width": .int(4), "height": .int(4), "filter": .string("trilinear")]))
        XCTAssertNil(spec(["glyphs": .string("12"), "filter": .string("trilinear")]))
        XCTAssertNil(spec(["values": .list([.int(1)]), "width": .int(1), "height": .int(1), "filter": .string("trilinear")]))
        XCTAssertEqual(spec(["values": .list([.int(1)]), "width": .int(1), "height": .int(1), "filter": .string("linear")])?.filter, .nearest)
        let sheet = spec(["asset": .string("a"), "grid": .list([.int(4), .int(256)])])
        XCTAssertEqual([sheet?.columns, sheet?.rows], [4, 256])
        XCTAssertNil(spec(["asset": .string("a"), "grid": .list([.int(0), .int(1)])]))
        XCTAssertNil(spec(["asset": .string("a"), "grid": .list([.int(1), .int(257)])]))
        XCTAssertNil(spec(["asset": .string("a"), "grid": .list([.int(1)])]))
    }

    func testAShaderTakesTwoTexturesAtMost() {
        let one = Value.record(LoomRecord(["asset": .string("a")]))
        XCTAssertEqual(LoomShaderTextureSpec.list(.list([one, one]))?.count, 2)
        XCTAssertNil(LoomShaderTextureSpec.list(.list([one, one, one])))
        XCTAssertNil(LoomShaderTextureSpec.list(.list([one, .null])))
        XCTAssertNil(LoomShaderTextureSpec.list(one))
    }

    func testOnlyAtlasesAndSmoothImagesAreShared() throws {
        XCTAssertTrue(try XCTUnwrap(spec(["glyphs": .string("12")])).isShared)
        XCTAssertTrue(try XCTUnwrap(spec(["asset": .string("a"), "filter": .string("trilinear")])).isShared)
        XCTAssertFalse(try XCTUnwrap(spec(["asset": .string("a")])).isShared)
        XCTAssertFalse(try XCTUnwrap(spec(["element": .string("a"), "filter": .string("trilinear")])).isShared)
        XCTAssertFalse(try XCTUnwrap(spec(["noise": .int(1), "width": .int(2), "height": .int(2)])).isShared)
    }

    func testTheSharedKeyTellsSamplersAndGridsApart() throws {
        let fields: [String: Value] = ["asset": .string("a")]
        let changes: [[String: Value]] = [[:], ["wrap": .string("repeat")], ["filter": .string("nearest")], ["filter": .string("trilinear")],
                                          ["grid": .list([.int(2), .int(1)])], ["grid": .list([.int(1), .int(2)])]]
        let keys = try changes.map { try XCTUnwrap(spec(fields.merging($0) { $1 })).sharedKey(3) }
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertEqual(try XCTUnwrap(spec(["asset": .string("b")])).sharedKey(3), keys[0])
        XCTAssertNotEqual(try XCTUnwrap(spec(fields)).sharedKey(4), keys[0])
    }

    func testTexturesShareOneBudget() throws {
        var reservations = [LoomTextureReservation]()
        let start = LoomTextureReservation.allocated
        for _ in 0..<((32 << 20) - start) / (4 << 20) { reservations.append(try XCTUnwrap(LoomTextureReservation(width: 1024, height: 1024))) }
        XCTAssertGreaterThanOrEqual(reservations.count, 7)
        let rest = ((32 << 20) - LoomTextureReservation.allocated) / 4096
        if rest > 0 { reservations.append(try XCTUnwrap(LoomTextureReservation(width: 1024, height: rest))) }
        XCTAssertNil(LoomTextureReservation(width: 1024, height: 1))
        reservations.removeFirst()
        XCTAssertNotNil(LoomTextureReservation(width: 1024, height: 1024))
        XCTAssertNil(LoomTextureReservation(width: 1024, height: 1024, mipmapped: true), "mip levels count a third more")
        reservations.removeAll()
        XCTAssertEqual(LoomTextureReservation.allocated, start)
        XCTAssertNil(LoomTextureReservation(width: 2049, height: 1))
    }

    func testNoiseAndValuesBecomeBytes() throws {
        let noise = try XCTUnwrap(LoomShaderTextureBytes(.noise(7, 3, 2)))
        XCTAssertEqual(noise.format, .gray)
        XCTAssertEqual(noise.bytesPerRow, 3)
        XCTAssertEqual(noise.bytes, [61, 233, 156, 237, 12, 219])
        let values = try XCTUnwrap(LoomShaderTextureBytes(.values([1.5, -2], 1, 2)))
        XCTAssertEqual(values.format, .float)
        XCTAssertEqual(values.bytesPerRow, 4)
        XCTAssertEqual(values.bytes, [0, 0, 0xC0, 0x3F, 0, 0, 0, 0xC0])
        XCTAssertEqual(LoomShaderTextureBytes(.values([Float(bitPattern: 0x0102_0304)], 1, 1))?.bytes, [4, 3, 2, 1])
        XCTAssertNil(LoomShaderTextureBytes(.asset("a")))
        XCTAssertNil(LoomShaderTextureBytes(.element("a")))
    }
}
