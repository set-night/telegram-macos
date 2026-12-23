import LoomCore
import LoomGame
import LoomGeometry
import XCTest

final class TileChunksTests: XCTestCase {
    private func grid(scale: Float = 2) -> LoomTileChunks {
        LoomTileChunks(LoomTilemap(width: 33, height: 16, tileWidth: 8, tileHeight: 4), scale: scale, side: 16)
    }

    func testChunksCoverTheMap() {
        XCTAssertEqual([grid().columns, grid().rows], [3, 1])
        XCTAssertEqual(grid().frame(2, 1), CGRect(x: 512, y: 128, width: 256, height: 128))
    }

    func testHalfAChunkAroundTheScreenIsShown() {
        func range(_ x: CGFloat, _ width: CGFloat, origin: CGFloat = 0) -> SIMD4<Int32>? {
            grid().range(visible: CGRect(x: x, y: 0, width: width, height: 10), origin: CGPoint(x: origin, y: 0))
        }
        XCTAssertEqual(range(0, 100), SIMD4(0, 0, 0, 0))
        XCTAssertEqual(range(0, 128), SIMD4(0, 0, 1, 0))
        XCTAssertEqual(range(384, 100), SIMD4(1, 0, 2, 0))
        XCTAssertEqual(range(400, 100), SIMD4(1, 0, 2, 0))
        XCTAssertEqual(range(400, 100, origin: 400), SIMD4(0, 0, 0, 0))
        XCTAssertEqual(range(5000, 100), SIMD4(3, 0, 2, 0))
        XCTAssertEqual(range(-5000, 100), SIMD4(0, 0, -1, 0))
        XCTAssertNil(range(.infinity, 100))
        XCTAssertNil(grid(scale: 0).range(visible: .zero, origin: .zero))
    }

    func testTheChunksSeenLongestAgoGoFirst() {
        XCTAssertEqual(LoomTileChunks.oldest([4: 9, 5: 1, 6: 3], 2), [5, 6])
        XCTAssertEqual(LoomTileChunks.oldest([4: 9], -1), [])
    }

    private let sheet = LoomSpriteSheet(image: "hero", frameWidth: 10, frameHeight: 20, columns: 2, clips: [
        LoomSpriteClip(name: "idle", frames: [0], fps: 1, loop: true), LoomSpriteClip(name: "walk", frames: [1], fps: 1, loop: true), LoomSpriteClip(name: "wave", frames: [2], fps: 1, loop: false),
    ])

    func testASpriteFollowsItsBody() {
        XCTAssertEqual(sheet.automaticClip(controller: nil, walks: true, animator: .init(clip: 0)), 1)
        XCTAssertNil(sheet.automaticClip(controller: nil, walks: true, animator: .init(clip: 1)))
        XCTAssertEqual(sheet.automaticClip(controller: nil, walks: false, animator: .init(clip: 1)), 0)
        XCTAssertNil(sheet.automaticClip(controller: nil, walks: false, animator: .init(clip: 0)))
        XCTAssertEqual(sheet.automaticClip(controller: "idle", walks: true, animator: .init(clip: 1)), 0)
        XCTAssertNil(sheet.automaticClip(controller: "jump", walks: true, animator: .init(clip: 0)))
        XCTAssertEqual(sheet.automaticClip(controller: "idle", walks: false, animator: .init(clip: 7)), 0)
    }

    func testAClipThatRunsOnceIsNotCutOff() {
        var animator = LoomSpriteAnimator(clip: 2)
        XCTAssertNil(sheet.automaticClip(controller: "walk", walks: false, animator: animator))
        _ = animator.advance(2, sheet: sheet, event: { _, _ in }, ended: { _ in })
        XCTAssertTrue(animator.finished)
        XCTAssertEqual(sheet.automaticClip(controller: "walk", walks: false, animator: animator), 1)
    }

    func testAFrameOutsideThePictureIsNotShown() {
        XCTAssertEqual(sheet.part(frame: 1, width: 20, height: 40), CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
        XCTAssertEqual(sheet.part(frame: 3, width: 20, height: 40), CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
        XCTAssertNil(sheet.part(frame: 4, width: 20, height: 40))
        XCTAssertNil(sheet.part(frame: 1, width: 19, height: 40))
    }

    func testKeysAndTheStickAddUp() {
        let keys = LoomPlatformerInput(held: ["a", "space"])
        XCTAssertEqual(keys, LoomPlatformerInput(move: -1, jump: true))
        XCTAssertEqual(LoomPlatformerInput(held: ["left", "d", "s"]), LoomPlatformerInput(move: 0, down: true))
        XCTAssertEqual(LoomPlatformerInput(move: -0.5, down: true).joined(with: keys), LoomPlatformerInput(move: -1, jump: true, down: true))
        XCTAssertEqual(LoomPlatformerInput(move: 0.25).joined(with: keys).move, -0.75)
    }
}
