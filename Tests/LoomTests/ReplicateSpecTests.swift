import Foundation
import LoomCore
import XCTest

final class ReplicateSpecTests: XCTestCase {
    func testASpecReadsItsArguments() throws {
        let value = Value.record(["count": .int(30), "rotation": .double(180), "x": .double(4), "delay": .double(0.025), "opacity": .double(-0.25)])
        let spec = try XCTUnwrap(LoomReplicateSpec(value, limit: 1000))
        XCTAssertEqual(spec.count, 30)
        XCTAssertEqual(spec.rotation, .pi, accuracy: 1e-9)
        XCTAssertEqual([spec.x, spec.y, spec.scale], [4, 0, 1])
        XCTAssertEqual(spec.delay, 0.025)
        XCTAssertEqual((0 ..< 6).map(spec.opacity), [1, 0.75, 0.5, 0.25, 0, 0])
    }

    func testTheCountIsAloneOrNamedAndStaysInItsLimit() {
        XCTAssertNil(LoomReplicateSpec(.null, limit: 10))
        XCTAssertEqual(LoomReplicateSpec(.int(4), limit: 10)?.count, 4)
        XCTAssertEqual(LoomReplicateSpec(.record(["value": .int(3)]), limit: 10)?.count, 3)
        XCTAssertEqual(LoomReplicateSpec(.int(5000), limit: 64)?.count, 64)
        XCTAssertEqual(LoomReplicateSpec(.int(0), limit: 64)?.count, 1)
        XCTAssertEqual(LoomReplicateSpec(.double(.nan), limit: 64)?.count, 1)
    }
}
