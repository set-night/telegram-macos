import Foundation
@testable import LoomCore
@testable import LoomUI
import XCTest

final class ElementMaskTests: XCTestCase {
    private let pixels = CGSize(width: 76, height: 64)

    private func plan(_ mask: Value, pixels: CGSize? = nil, hides: Bool = false) -> LoomElementMask {
        LoomElementMask(mask, width: 200, pixels: pixels, hidesPicture: hides)
    }

    private func sliced(_ slice: Value, _ scale: Value) -> LoomSlicedMask? {
        LoomSlicedMask(LoomRecord(["image": .string("bubble"), "slice": slice, "assetScale": scale]), pixels: pixels)
    }

    func testAMaskPicksOneEffect() throws {
        XCTAssertEqual(plan(.null), .none)
        XCTAssertEqual(plan(.string("star")), .none)
        XCTAssertEqual(plan(.string("circle")), .circle)
        XCTAssertEqual(plan(.record(["value": .string("capsule")])), .capsule)
        XCTAssertEqual(plan(.string("shimmer")), .shimmer)
        XCTAssertEqual(plan(.string("pending")), .sweep(LoomPendingSweep()))
        XCTAssertEqual(plan(.record(["value": .string("thinking"), "period": .int(2)])), .sweep(LoomPendingSweep(band: 200, alpha: 0.6, period: 2, curve: .easeInOut)))
        for name in ["content", "row", "thumb"] { XCTAssertEqual(plan(.string(name)), .paintedElsewhere) }
        XCTAssertEqual(plan(.record(["value": .string("content")])), .none)
    }

    func testAPathWinsOverAPictureAndAPictureOverAShape() {
        let path = LoomRecord(["path": .string("M0,0 L1,1"), "image": .string("star")])
        XCTAssertEqual(plan(.record(path), pixels: pixels), .path("M0,0 L1,1", path))
        let picture = Value.record(["value": .string("circle"), "image": .string("star")])
        XCTAssertEqual(plan(picture, pixels: pixels), .picture(nil))
        XCTAssertEqual(plan(picture), .circle)
        XCTAssertEqual(plan(picture, pixels: pixels, hides: true), .none)
        XCTAssertEqual(plan(.string("circle"), hides: true), .circle)
    }

    func testACircleIsCentredAndACapsuleFillsItsElement() {
        let wide = CGSize(width: 60, height: 40)
        let circle = LoomElementMask.plate(in: wide, circle: true), capsule = LoomElementMask.plate(in: wide, circle: false)
        XCTAssertEqual(circle.rect, CGRect(x: 10, y: 0, width: 40, height: 40))
        XCTAssertEqual(circle.radius, 20)
        XCTAssertEqual(capsule.rect, CGRect(x: 0, y: 0, width: 60, height: 40))
        XCTAssertEqual(capsule.radius, 20)
        XCTAssertEqual(LoomElementMask.plate(in: CGSize(width: 40, height: 60), circle: true).rect, CGRect(x: 0, y: 10, width: 40, height: 40))
    }

    func testCapsKeepTheirSizeAndTheMiddleStretches() throws {
        let mask = try XCTUnwrap(sliced(.string("slice 16 21 14, 16"), .int(2)))
        XCTAssertEqual(mask.scale, 2)
        XCTAssertEqual(mask.center, LoomImageTransform.contentsCenter(NSEdgeInsets(top: 16, left: 21, bottom: 14, right: 16), imageSize: CGSize(width: 38, height: 32)))
        XCTAssertFalse(mask.flipsOwner)
        XCTAssertEqual(sliced(.string("slice 0 20 0 17"), .double(2))?.center.height, 1)
        let flipped = LoomRecord(["slice": .string("slice 0 0 0 0"), "assetScale": .int(1), "flipOwner": .bool(true)])
        XCTAssertEqual(LoomSlicedMask(flipped, pixels: pixels)?.flipsOwner, true)
    }

    func testCapsThatDoNotFitLeaveAWholePicture() {
        let caps = Value.string("slice 16 21 15 16")
        XCTAssertNotNil(sliced(caps, .int(2)))
        for bad in ["sliced 16 21 15 16", "slice16 21 15 16", "slice 16", "slice 16 21 15 16 1", "slice 16 21 15 16 x", "slice 16 x 15 16", "slice 16 -21 15 16", "slice 16 inf 15 16",
                    "slice 16 21 15 nan", "slice 16 21 16 16", "slice 16 22 15 16"] {
            XCTAssertNil(sliced(.string(bad), .int(2)), bad)
        }
        for scale in [Value.double(0), .double(-1), .double(.infinity), .double(.leastNonzeroMagnitude), .bool(true), .string("2"), .null] {
            XCTAssertNil(sliced(caps, scale))
        }
        XCTAssertNil(sliced(.null, .int(2)))
        let uncapped = LoomRecord(["slice": .string("slice 0 0 0 0"), "assetScale": .int(2)])
        for empty in [CGSize(width: 0, height: 64), CGSize(width: 76, height: 0)] { XCTAssertNil(LoomSlicedMask(uncapped, pixels: empty)) }
        let tiny = LoomRecord(["slice": .string("slice 0 0 0 0"), "assetScale": .double(4e-307)])
        for size in [pixels, CGSize(width: 64, height: 76)] { XCTAssertNil(LoomSlicedMask(tiny, pixels: size)) }
    }

    func testAnAxisWithoutCapsMayBeThinnerThanAPoint() {
        let tall = LoomRecord(["slice": .string("slice 16 0 15 0"), "assetScale": .int(2)]), wide = LoomRecord(["slice": .string("slice 0 21 0 16"), "assetScale": .int(2)])
        XCTAssertEqual(LoomSlicedMask(tall, pixels: CGSize(width: 1, height: 64))?.center.width, 1)
        XCTAssertEqual(LoomSlicedMask(wide, pixels: CGSize(width: 76, height: 1))?.center.height, 1)
    }
}
