import Foundation
import LoomGeometry
import XCTest
@testable import LoomCore

final class TextGeometryTests: XCTestCase {
    func testAPathTurnsOnceAroundItsRectangle() {
        let path = LoomRoundedRectPath(rect: CGRect(x: 0, y: 0, width: 100, height: 60), radius: 10)
        XCTAssertEqual(path.length, 240 + 20 * CGFloat.pi, accuracy: 0.0001)
        XCTAssertEqual(path.point(at: 0).point, CGPoint(x: 10, y: 0))
        XCTAssertEqual(path.point(at: -path.length).point.x, 10, accuracy: 0.0001)
        XCTAssertEqual(path.point(at: 40, inset: 5).point.y, 5, accuracy: 0.0001)
        let turns = path.unwrappedAngles(steps: 64, inset: 0)
        XCTAssertEqual(turns.count, 65)
        XCTAssertTrue(zip(turns, turns.dropFirst()).allSatisfy { $0.angle <= $1.angle + 0.0001 })
        XCTAssertEqual(turns[64].angle, 2 * .pi, accuracy: 0.0001)
    }

    func testAPathSpecClampsItsNumbers() throws {
        XCTAssertNil(LoomTextPathSpec(.string("x")))
        let spec = try XCTUnwrap(LoomTextPathSpec(.record(["speed": .double(99_999), "repeat": .int(20), "radius": .double(-4), "anchor": .string("center")])))
        XCTAssertEqual(spec.speed, 10_000)
        XCTAssertEqual(spec.copies, 8)
        XCTAssertEqual(spec.radius, 0)
        XCTAssertTrue(spec.centered)
        XCTAssertNil(spec.rect)
    }

    func testClustersKeepTheirPlacesOnThePath() throws {
        func cluster(_ line: Int, _ location: Int, _ x: CGFloat, _ start: CGFloat) -> LoomTextPathCluster {
            LoomTextPathCluster(line: line, location: location, x: x, advance: 10, lineStart: start)
        }
        let rightToLeft = [cluster(1, 6, 0, 20), cluster(0, 0, 10, 0), cluster(0, 2, 0, 0)]
        XCTAssertEqual(LoomTextPathCluster.distances(rightToLeft, tracking: 0), [25, 15, 5])
        XCTAssertEqual(LoomTextPathCluster.distances(rightToLeft, tracking: 2), [30, 18, 6])
        let spec = try XCTUnwrap(LoomTextPathSpec(.record(["repeat": .int(2), "offset": .double(7)])))
        XCTAssertEqual(spec.distance(5, copy: 0, travelled: 3, length: 100), 15)
        XCTAssertEqual(spec.distance(5, copy: 1, travelled: 3, length: 100), 65)
    }

    func testStreamedTextKeepsWholeWords() {
        XCTAssertEqual(LoomStreamedText.sharedPrefix("one two", "one two three"), 7)
        XCTAssertEqual(LoomStreamedText.sharedPrefix("one two", "one ten"), 4)
        XCTAssertEqual(LoomStreamedText.sharedPrefix("", "one"), 0)
        XCTAssertTrue(LoomStreamedText.isNumericUpdate("12:34 left", "9:05 left"))
        XCTAssertFalse(LoomStreamedText.isNumericUpdate("12 left", "12 right"))
    }

    func testSolidPartsStayInsideTheRoundedRectangle() throws {
        let rect = CGRect(x: 1, y: 2, width: 40, height: 20)
        let parts = try XCTUnwrap(LoomFillGeometry.solidParts(of: rect, radius: 4, under: CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: 0, ty: 0)))
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[0], CGRect(x: 1, y: 6, width: 40, height: 12))
        XCTAssertTrue(parts.allSatisfy(rect.contains))
        XCTAssertNil(LoomFillGeometry.solidParts(of: rect, radius: 4, under: CGAffineTransform(a: 1, b: 1, c: 0, d: 1, tx: 0, ty: 0)))
    }
}
