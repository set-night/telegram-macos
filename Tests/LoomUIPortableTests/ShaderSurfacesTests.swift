import XCTest
@testable import LoomUI

final class ShaderSurfacesTests: XCTestCase {
    private final class Area {}

    private final class Surface: LoomShaderSurface {
        typealias Space = Area

        let width: Int, height: Int
        let bytes: Int
        var isInUse = false

        init(_ width: Int, _ height: Int, bytes: Int? = nil) {
            self.width = width
            self.height = height
            self.bytes = bytes ?? width * height
        }
    }

    private final class Clock {
        var now = 10.0
        var jobs: [(at: Double, body: () -> Void)] = []

        func pool(byteLimit: Int = 100) -> LoomSurfacePool<Surface> {
            LoomSurfacePool(byteLimit: byteLimit, lifetime: 1, now: { self.now }, after: { self.jobs.append((self.now + $0, $1)) })
        }

        func advance(_ time: Double) {
            now += time
            let due = jobs.filter { $0.at <= now }
            jobs.removeAll { $0.at <= now }
            due.forEach { $0.body() }
        }
    }

    private let space = Area()

    func testThePoolLendsOnlyAFreeSurfaceOfTheSameSizeAndSpace() {
        let pool = Clock().pool(), a = Surface(4, 5), b = Surface(4, 5)
        pool.put([a, b], space: space)
        XCTAssertEqual(pool.count, 2)
        XCTAssertNil(pool.take(width: 5, height: 5, space: space))
        XCTAssertNil(pool.take(width: 4, height: 4, space: space))
        XCTAssertNil(pool.take(width: 4, height: 5, space: Area()))
        a.isInUse = true
        XCTAssertTrue(pool.take(width: 4, height: 5, space: space) === b)
        XCTAssertNil(pool.take(width: 4, height: 5, space: space))
        XCTAssertEqual([pool.count, pool.reuses], [1, 1])
        pool.removeAll()
        a.isInUse = false
        XCTAssertNil(pool.take(width: 4, height: 5, space: space))
    }

    func testThePoolDropsTheOldestAboveItsLimit() {
        let pool = Clock().pool(), first = Surface(4, 10), second = Surface(5, 10), third = Surface(6, 5)
        pool.put([first, Surface(1, 1, bytes: 101), second], space: space)
        XCTAssertEqual(pool.count, 2)
        pool.put([third], space: space)
        XCTAssertEqual(pool.count, 2)
        XCTAssertNil(pool.take(width: 4, height: 10, space: space))
        XCTAssertTrue(pool.take(width: 5, height: 10, space: space) === second)
        pool.put([first, Surface(1, 30)], space: space)
        XCTAssertEqual(pool.count, 3, "a lent surface no longer counts")
        pool.removeAll()
        pool.put([first, second], space: space)
        XCTAssertEqual(pool.count, 2, "an emptied pool starts at zero")
    }

    func testThePoolForgetsASurfaceAfterItsLifetime() {
        let clock = Clock(), pool = clock.pool()
        pool.put([], space: space)
        XCTAssertTrue(clock.jobs.isEmpty)
        pool.put([Surface(4, 10)], space: space)
        clock.advance(0.5)
        pool.put([Surface(5, 10)], space: space)
        XCTAssertEqual(clock.jobs.count, 1)
        clock.advance(0.5)
        XCTAssertEqual(pool.count, 1)
        XCTAssertEqual(clock.jobs.count, 1, "what is left is looked at once more")
        pool.put([Surface(5, 10)], space: space)
        XCTAssertEqual(pool.count, 2, "what is gone no longer counts")
        clock.advance(1)
        XCTAssertEqual(pool.count, 0)
        XCTAssertTrue(clock.jobs.isEmpty)
        pool.put([Surface(4, 10)], space: space)
        XCTAssertEqual(clock.jobs.count, 1)
    }

    func testARingHasThreeSurfacesAndSkipsTheShownOne() throws {
        var made: [Surface] = []
        let ring = LoomSurfaceRing<Surface>(pool: Clock().pool()) { width, height, _ in made.append(Surface(width, height)); return made.last }
        let first = try XCTUnwrap(ring.next(width: 4, height: 3, space: space))
        XCTAssertEqual([first.index, first.frame.width, first.frame.height], [0, 4, 3])
        XCTAssertEqual(ring.next(width: 4, height: 3, space: space)?.index, 0)
        ring.show(0)
        XCTAssertEqual(ring.next(width: 4, height: 3, space: space)?.index, 1)
        ring.show(1)
        XCTAssertTrue(try XCTUnwrap(ring.next(width: 4, height: 3, space: space)).frame === first.frame)
        made[0].isInUse = true
        XCTAssertEqual(ring.next(width: 4, height: 3, space: space)?.index, 2)
        made[2].isInUse = true
        XCTAssertNil(ring.next(width: 4, height: 3, space: space))
        XCTAssertEqual([made.count, ring.surfaces.count], [3, 3])
    }

    func testARingStartsOverForAnotherSizeOrSpace() throws {
        let pool = Clock().pool(byteLimit: 1 << 20)
        var made = 0
        let ring = LoomSurfaceRing<Surface>(pool: pool) { width, height, _ in made += 1; return Surface(width, height) }
        let first = try XCTUnwrap(ring.next(width: 4, height: 3, space: space))
        ring.show(0)
        XCTAssertEqual(ring.next(width: 5, height: 3, space: space)?.frame.width, 5)
        XCTAssertEqual([pool.count, ring.surfaces.count], [1, 1])
        XCTAssertTrue(try XCTUnwrap(ring.next(width: 4, height: 3, space: space)).frame === first.frame, "the pool gives the old one back")
        XCTAssertEqual(made, 2)
        XCTAssertEqual(ring.next(width: 4, height: 6, space: space)?.frame.height, 6, "another height alone is another size")
        XCTAssertEqual(ring.next(width: 4, height: 3, space: space)?.frame.height, 3)
        let other = Area()
        XCTAssertFalse(try XCTUnwrap(ring.next(width: 4, height: 3, space: other)).frame === first.frame)
        XCTAssertEqual(ring.next(width: 4, height: 3, space: other)?.index, 0, "nothing of the new ring is shown yet")
        ring.removeAll()
        XCTAssertTrue(ring.surfaces.isEmpty)
        XCTAssertNil(LoomSurfaceRing<Surface>(pool: pool) { _, _, _ in nil }.next(width: 9, height: 9, space: space))
    }

    func testAResizableRingLeavesRoomToGrow() throws {
        XCTAssertEqual([1, 40, 128, 200].map { LoomSurfaceRing<Surface>.roomy($0) }, [48, 80, 160, 256])
        var made = 0
        let ring = LoomSurfaceRing<Surface>(pool: Clock().pool(byteLimit: 0)) { width, height, _ in made += 1; return Surface(width, height) }
        func next(_ width: Int, _ height: Int, resizable: Bool = true) throws -> [Int] {
            let next = try XCTUnwrap(ring.next(width: width, height: height, space: space, resizable: resizable))
            return [next.frame.width, next.frame.height]
        }
        XCTAssertEqual(try next(40, 30), [40, 30], "the first surface has the exact size")
        XCTAssertEqual(try next(42, 31), [80, 64])
        XCTAssertEqual(try next(80, 64), [80, 64])
        XCTAssertEqual(try next(50, 36), [80, 64])
        XCTAssertEqual(made, 2)
        XCTAssertEqual(try next(8, 36), [80, 64])
        XCTAssertEqual(try next(8, 6), [48, 48], "far too large a surface is replaced")
        XCTAssertEqual(try next(8, 49), [48, 96])
        XCTAssertEqual(try next(49, 49), [96, 96])
        XCTAssertEqual(try next(49, 49, resizable: false), [49, 49])
        let other = try XCTUnwrap(ring.next(width: 20, height: 20, space: Area(), resizable: true)).frame
        XCTAssertEqual([other.width, other.height], [20, 20], "another color space starts with the exact size")
    }

    func testStillImagesInUseStayAndIdleOnesAreBounded() {
        let images = LoomStillImages<Surface>(idleLimit: 100) { $0.bytes }, image = Surface(4, 10)
        XCTAssertNil(images.acquire(1))
        XCTAssertTrue(images.insert(1, image) === image)
        XCTAssertTrue(images.acquire(1) === image)
        XCTAssertTrue(images.insert(1, Surface(9, 9)) === image, "the first image of a key wins")
        XCTAssertEqual(images.renders, 1)
        images.release(1)
        images.release(1)
        XCTAssertEqual(images.idleBytes, 0)
        images.release(1)
        XCTAssertEqual(images.idleBytes, 40)
        images.release(1)
        XCTAssertEqual(images.idleBytes, 40, "nobody is left to release it")
        XCTAssertNotNil(images.acquire(1))
        XCTAssertEqual(images.idleBytes, 0)
        images.release(1)
        for key in 2...4 {
            _ = images.insert(key, image)
            images.release(key)
        }
        XCTAssertEqual([images.idleBytes, images.count], [80, 2])
        XCTAssertNil(images.acquire(2))
        XCTAssertNotNil(images.acquire(3))
        images.drain()
        XCTAssertEqual([images.idleBytes, images.count], [0, 1])
        XCTAssertNil(images.acquire(4))
        XCTAssertNotNil(images.acquire(3))
        images.release(9)
        XCTAssertEqual(images.count, 1)
    }
}
