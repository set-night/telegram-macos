import LoomGeometry
import XCTest
@testable import LoomCore

final class ShaderRequestTests: XCTestCase {
    private func request(_ fields: [String: Value]) -> LoomShaderRequest { LoomShaderRequest(.record(LoomRecord(fields))) }

    func testReadsTheFieldsOfAShader() {
        let plain = request(["value": .string("wave")])
        XCTAssertEqual(plain, LoomShaderRequest(.string("wave")))
        XCTAssertEqual(plain.name, "wave")
        XCTAssertEqual(plain.arguments, [])
        XCTAssertEqual([plain.animated, plain.fill, plain.still, plain.tweensArguments, plain.namesInstances], [false, false, false, false, false])
        XCTAssertEqual(plain.clock, .null)
        for (field, read) in ["animated": \.animated, "fill": \.fill, "still": \.still, "animatesArgs": \.tweensArguments] as [String: KeyPath<LoomShaderRequest, Bool>] {
            XCTAssertTrue(request([field: .bool(true)])[keyPath: read], field)
            XCTAssertFalse(request([field: .bool(false)])[keyPath: read], field)
        }
        let full = request(["args": .list([.int(1), .string("red")]), "clock": .record(["speed": .int(2)]), "passes": .list([]), "instances": .list([]), "textures": .list([])])
        XCTAssertEqual(full.name, "")
        XCTAssertEqual(full.arguments, [.int(1), .string("red")])
        XCTAssertEqual(full.clock, .record(["speed": .int(2)]))
        XCTAssertEqual([full.passes, full.instances, full.textures], [.list([]), .list([]), .list([])])
        XCTAssertEqual(LoomShaderRequest(.null).name, "")
    }

    func testANullListOfPassesOrInstancesIsNoList() {
        let empty = request(["passes": .null, "instances": .null, "textures": .null])
        XCTAssertNil(empty.passes)
        XCTAssertNil(empty.instances)
        XCTAssertTrue(empty.namesInstances)
        XCTAssertEqual(empty.textures, .null, "textures that can't be read refuse the shader")
    }

    func testUntrustedDocumentsGetBuiltInShadersWithoutTextures() {
        XCTAssertTrue(LoomShaderRequest(.string("aurora")).isAllowed(trusted: false))
        XCTAssertFalse(LoomShaderRequest(.string("mine")).isAllowed(trusted: false))
        XCTAssertTrue(LoomShaderRequest(.string("mine")).isAllowed(trusted: true))
        XCTAssertFalse(request(["value": .string("aurora"), "textures": .list([])]).isAllowed(trusted: false))
        XCTAssertTrue(request(["value": .string("aurora"), "textures": .list([])]).isAllowed(trusted: true))
    }

    func testArgumentsFillEightSlots() {
        var asked: [Value] = []
        let packed = LoomShaderUniforms.pack([.int(4), .list([.int(1), .string("2.5"), .null, .bool(true), .int(9)]), .string("red"), .bool(true), .null, .string("none")]) { value in
            asked.append(value)
            return value == .string("red") ? [1, 0.5, 0.25, 0.75] : nil
        }
        XCTAssertEqual(packed.count, 32)
        XCTAssertEqual(Array(packed.prefix(24)), [4, 0, 0, 0, 1, 2.5, 0, 1, 1, 0.5, 0.25, 0.75, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(asked, [.string("red"), .string("none")])
        let many = LoomShaderUniforms.pack(Array(repeating: .int(3), count: 20)) { _ in nil }
        XCTAssertEqual(many.count, 32)
        XCTAssertEqual(LoomShaderUniforms.value(slot: 7, of: many), [3, 0, 0, 0])
        XCTAssertEqual(LoomShaderUniforms.pack([.int(4), .list([.int(5)])], number: { _ in 8 }) { _ in nil }.prefix(5), [8, 0, 0, 0, 8])
        XCTAssertTrue(LoomShaderUniforms.pack([.double(.nan)]) { _ in nil }[0].isNaN)
    }

    func testUntrustedArgumentsAreBounded() {
        XCTAssertEqual(LoomShaderUniforms.bounded([1, 100, -100, .infinity, .nan, 64, -64.5]), [1, 64, -64, 0, 0, 64, -64])
    }

    func testAPointerTakesOneSlot() {
        var arguments = (0..<32).map { Float($0) }
        LoomShaderUniforms.set([9, 8, 7, 6], slot: 2, in: &arguments)
        XCTAssertEqual(Array(arguments[7..<13]), [7, 9, 8, 7, 6, 12])
        XCTAssertEqual(LoomShaderUniforms.value(slot: 2, of: arguments), [9, 8, 7, 6])
        XCTAssertEqual(LoomShaderUniforms.value(slot: 7, of: arguments), [28, 29, 30, 31])
    }

    func testTheTimeStartsOverEveryHour() {
        XCTAssertEqual(LoomShaderUniforms.seconds(12.5), 12.5)
        XCTAssertEqual(LoomShaderUniforms.seconds(3599.5), 3599.5)
        XCTAssertEqual(LoomShaderUniforms.seconds(3601.5), 1.5)
        XCTAssertEqual(LoomShaderUniforms.seconds(-3601.5), -1.5)
    }

    func testTheUniformBlock() {
        let size = CGSize(width: 10.2, height: 5)
        let block = LoomShaderUniforms.block(size: size, scale: 2, time: 3, arguments: Array(repeating: 7, count: 32))
        XCTAssertEqual(block.count, 40)
        XCTAssertEqual(Array(block.prefix(5)), [10.2, 5, 3, 2, 7])
        XCTAssertEqual(Array(block.suffix(5)), [7, 2, 2, 21, 10])
        XCTAssertEqual(LoomShaderUniforms.pixels(size, scale: 2)?.width, 21)
        XCTAssertEqual(LoomShaderUniforms.pixels(CGSize(width: 5, height: 10.2), scale: 2)?.height, 21)
        for size in [CGSize(width: 0, height: 5), CGSize(width: 5, height: 0), CGSize(width: 5, height: -1), CGSize(width: CGFloat.infinity, height: 5), CGSize(width: 5, height: CGFloat.nan)] {
            XCTAssertNil(LoomShaderUniforms.pixels(size, scale: 2), "\(size)")
        }
    }
}
