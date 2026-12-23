@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class LateMotionTests: XCTestCase {
    private final class Stage {
        let painter: Painter
        private let session: LoomLayoutSession
        private var seen: [(canvas: Canvas, rect: CGRect)] = []

        init(_ dot: String, _ copies: String) throws {
            let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
            let document = try LoomCompiler.compile("""
            state on = false
            ZStack(alignment: .topLeading) { \(dot) }.frame(width: 100, height: 100).replicate(\(copies))
            """)
            painter = Painter(type: type, images: images, document: document)
            session = LoomLayoutSession(document: document, measurer: type, visibleRowsOnly: true)
            painter.art = { [unowned self] _, canvas, rect in
                self.seen.append((canvas, rect))
                return true
            }
            _ = draw(0)
        }

        func draw(_ time: Double, on: Bool? = nil) -> (copies: [(canvas: Canvas, rect: CGRect)], wake: Double?) {
            if let on { session.runtime.set("on", .bool(on)) }
            let size = CGSize(width: 100, height: 100), root = session.layout(in: size)
            seen = []
            painter.time = time
            let wake = painter.paint(root, size: size, background: .clear)
            return (seen, wake)
        }
    }

    private static let sliding = "Image(\"dot\").frame(width: 10, height: 10).offset(x: on ? 40 : 0).animation(duration: 1, curve: \"linear\")"

    private func check(_ stage: Stage, _ time: Double, on: Bool? = nil, _ places: [Double], moves: Bool, line: UInt = #line) {
        let drawn = stage.draw(time, on: on)
        XCTAssertEqual(drawn.copies.count, places.count, line: line)
        for (copy, place) in zip(drawn.copies, places) { XCTAssertEqual(copy.canvas.t.tx, place, accuracy: 1e-9, line: line) }
        XCTAssertEqual(drawn.wake != nil, moves, line: line)
    }

    func testEveryCopyMovesLaterThanThePreviousOne() throws {
        let stage = try Stage(Self.sliding, "count: 3, delay: 0.5")
        check(stage, 1, [0, 0, 0], moves: false)
        check(stage, 2, on: true, [0, 0, 0], moves: true)
        check(stage, 2.25, [10, 0, 0], moves: true)
        check(stage, 2.75, [30, 10, 0], moves: true)
        check(stage, 3.25, [40, 30, 10], moves: true)
        check(stage, 3.75, [40, 40, 30], moves: true)
        check(stage, 4, [40, 40, 40], moves: false)
        check(stage, 9, [40, 40, 40], moves: false)
    }

    func testAnInterruptedMotionReachesEveryCopyWithoutAJump() throws {
        let stage = try Stage(Self.sliding, "count: 3, delay: 0.5")
        check(stage, 2, on: true, [0, 0, 0], moves: true)
        check(stage, 2.5, on: false, [20, 0, 0], moves: true)
        check(stage, 2.75, [15, 10, 0], moves: true)
        check(stage, 3, [10, 20, 0], moves: true)
        check(stage, 3.25, [5, 15, 10], moves: true)
        check(stage, 3.5, [0, 10, 20], moves: true)
        check(stage, 4, [0, 0, 10], moves: true)
        check(stage, 4.5, [0, 0, 0], moves: false)
    }

    func testAChangeAfterTheFirstCopyArrivedKeepsTheOthersMoving() throws {
        let stage = try Stage(Self.sliding, "count: 2, delay: 2")
        check(stage, 2, on: true, [0, 0], moves: true)
        check(stage, 3.5, [40, 0], moves: true)
        check(stage, 4, on: false, [40, 0], moves: true)
        check(stage, 4.5, [20, 20], moves: true)
        check(stage, 5.5, [0, 40], moves: true)
        check(stage, 6.5, [0, 20], moves: true)
        check(stage, 7, [0, 0], moves: false)
    }

    func testAChangeWithoutAnimationReachesAllCopiesAtOnce() throws {
        let stage = try Stage(Self.sliding.replacingOccurrences(of: "duration: 1", with: "duration: on ? 0 : 1"), "count: 2, delay: 0.5")
        check(stage, 1, on: true, [40, 40], moves: false)
        check(stage, 2, on: false, [40, 40], moves: true)
        check(stage, 2.25, [30, 40], moves: true)
        check(stage, 2.5, on: true, [40, 40], moves: false)
    }

    func testSizeAndOpacityAreLateToo() throws {
        let stage = try Stage("Image(\"dot\").frame(width: on ? 40 : 20, height: 10).opacity(on ? 1 : 0.5).animation(duration: 1, curve: \"linear\")", "count: 2, delay: 0.5")
        _ = stage.draw(2, on: true)
        let copies = stage.draw(2.75).copies
        XCTAssertEqual(copies.count, 2)
        for (copy, (width, alpha)) in zip(copies, [(35.0, 0.875), (25.0, 0.625)]) {
            XCTAssertEqual(Double(copy.rect.width), width, accuracy: 1e-9)
            XCTAssertEqual(copy.canvas.alpha, alpha, accuracy: 1e-9)
            XCTAssertEqual(copy.canvas.t.tx, 0, accuracy: 1e-9)
        }
    }

    func testAMotionRunsUntilTheLastCopyArrives() {
        let curve = LoomCurve(kind: .timing("linear"), duration: 1, delay: 0)
        var track = Track(0.0), late = LateTrack<Double>()
        func follow(_ time: Double, to target: Double) -> [Double?] {
            _ = track.aim(target, curve, at: time)
            return [0.5, 2].map { late.follow(track, lag: $0, longest: 2, at: time) }
        }
        XCTAssertEqual(follow(1, to: 0), [nil, nil])
        XCTAssertFalse(late.runs)
        XCTAssertEqual(follow(2, to: 1), [0, 0])
        XCTAssertEqual(follow(3.25, to: 1), [0.75, 0])
        XCTAssertFalse(track.running)
        XCTAssertEqual(follow(4.5, to: 1), [nil, 0.5])
        XCTAssertTrue(late.runs)
        XCTAssertEqual(follow(5, to: 1), [nil, nil])
        XCTAssertFalse(late.runs)
    }

    func testCopiesMoveTogetherWithoutADelay() throws {
        let stage = try Stage(Self.sliding, "count: 3")
        check(stage, 2, on: true, [0, 0, 0], moves: true)
        check(stage, 2.25, [10, 10, 10], moves: true)
        check(stage, 3, [40, 40, 40], moves: false)
    }

    func testReducedMotionKeepsCopiesStill() throws {
        let playing = "Image(\"dot\").frame(width: 10, height: 10).offset(x: on ? 40 : 0).keyframes(x: [0, 80], duration: 1, repeat: true)"
        for dot in [Self.sliding, playing] {
            for copies in ["count: 3", "count: 3, delay: 0.5"] {
                let stage = try Stage(dot, copies)
                stage.painter.reducesMotion = true
                check(stage, 1.3, [0, 0, 0], moves: false)
                check(stage, 2, on: true, [40, 40, 40], moves: false)
                check(stage, 2.25, [40, 40, 40], moves: false)
            }
        }
    }
}
