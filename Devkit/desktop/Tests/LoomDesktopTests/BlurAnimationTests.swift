@testable import LoomDesktop
import CLoomHost
import LoomCompiler
import LoomCore
import XCTest

final class BlurAnimationTests: XCTestCase {
    private final class Stage {
        let session: LoomLayoutSession
        let painter: Painter
        let size = CGSize(width: 200, height: 100)

        init(_ source: String) throws {
            let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
            session = LoomLayoutSession(document: try LoomCompiler.compile(source), measurer: type)
            painter = Painter(type: type, images: images, document: session.runtime.document)
        }

        @discardableResult
        func draw(_ time: Double, _ changes: [String: Value] = [:]) -> Double? {
            for (name, value) in changes { session.runtime.set(name, value) }
            let root = session.layout(in: size)
            painter.time = time
            return painter.paint(root, size: size, background: Ink(1, 1, 1))
        }

        func radius() throws -> Double {
            func find(_ e: Element) -> Element? { e.style.id == "box" ? e : e.children.lazy.compactMap(find).first }
            let e = try XCTUnwrap(find(session.runtime.root))
            return painter.animated(e)?.blur ?? painter.look(e).blur
        }

        func paint(_ time: Double, _ changes: [String: Value] = [:]) throws -> (radius: Double, wake: Double?) {
            let wake = draw(time, changes)
            return (try radius(), wake)
        }
    }

    private static var replay: () -> Void = {}

    private func source(_ modifiers: String, _ view: String = "Rect().fill(\"red\").frame(width: 60, height: 40)") -> String {
        "state radius = 0\nZStack { \(view)\(modifiers).id(\"box\") }.fillWidth().fillHeight()"
    }

    private func shot(_ source: String, _ frames: [(time: Double, changes: [String: Value])]) throws -> Data {
        let stage = try Stage(source)
        Self.replay = { for frame in frames { stage.draw(frame.time, frame.changes) } }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer {
            Self.replay = {}
            try? FileManager.default.removeItem(at: file)
        }
        let captured = loom_host_capture(file.path, 200, 100, 1, { _, _, _, _ in BlurAnimationTests.replay() }, { _, _, _, _, _, _ in }, { _, _, _, _, _ in }, { _, _, _ in }, { _ in false })
        XCTAssertTrue(captured)
        return try Data(contentsOf: file)
    }

    func testTheRadiusMovesBetweenBothStatesAndThenRests() throws {
        let stage = try Stage(source(".blur(radius).animation(duration: 1, curve: \"linear\")"))
        XCTAssertEqual(try stage.paint(0).radius, 0)
        XCTAssertNil(try stage.paint(1).wake)
        let first = try stage.paint(2, ["radius": .int(8)])
        XCTAssertEqual(first.radius, 0)
        XCTAssertNotNil(first.wake)
        for (time, radius) in [(2.25, 2.0), (2.5, 4), (2.75, 6)] {
            let next = try stage.paint(time)
            XCTAssertEqual(next.radius, radius, accuracy: 1e-9)
            XCTAssertNotNil(next.wake)
        }
        for time in [3.0, 4] {
            let last = try stage.paint(time)
            XCTAssertEqual(last.radius, 8)
            XCTAssertNil(last.wake)
        }
        XCTAssertEqual(try stage.paint(5, ["radius": .int(0)]).radius, 8)
        XCTAssertEqual(try stage.paint(5.75).radius, 2, accuracy: 1e-9)
        let sharp = try stage.paint(6)
        XCTAssertEqual(sharp.radius, 0)
        XCTAssertNil(sharp.wake)
    }

    func testTheRadiusFollowsTheCurveAndItsDelay() throws {
        let stage = try Stage(source(".blur(radius).animation(duration: 1, curve: \"easeIn\", delay: 0.5)"))
        stage.draw(0)
        stage.draw(1, ["radius": .int(10)])
        XCTAssertEqual(try stage.paint(1.5).radius, 0, accuracy: 1e-9)
        let curve = LoomCurve(kind: .timing("easeIn"), duration: 1, delay: 0.5)
        for time in [1.75, 2, 2.25] {
            let radius = try stage.paint(time).radius
            XCTAssertEqual(radius, 10 * curve.progress(at: time - 1), accuracy: 1e-9)
            XCTAssertLessThan(radius, 10 * (time - 1.5))
        }
    }

    func testAnInterruptedRadiusTurnsBackAndStaysInItsLimits() throws {
        let stage = try Stage(source(".blur(radius).animation(duration: 1, curve: \"linear\")"))
        stage.draw(0)
        stage.draw(1, ["radius": .int(300)])
        XCTAssertEqual(try stage.paint(1.5, ["radius": .int(-40)]).radius, 100, accuracy: 1e-9)
        XCTAssertEqual(try stage.paint(2).radius, 50, accuracy: 1e-9)
        XCTAssertEqual(try stage.paint(2.5).radius, 0)
    }

    func testOnlyAnAnimatedRadiusTakesTime() throws {
        for modifiers in ["", ".animation(duration: 0)", ".colorAnimation(duration: 1, curve: \"linear\")"] {
            let stage = try Stage(source(".blur(radius)\(modifiers)"))
            stage.draw(0)
            let changed = try stage.paint(1, ["radius": .int(8)])
            XCTAssertEqual(changed.radius, 8, modifiers)
            XCTAssertNil(changed.wake, modifiers)
        }
    }

    func testAFrameOnTheWayMatchesAStillViewWithThatRadius() throws {
        for view in ["Text(\"Hidden\").font(24)", "ZStack { Rect().fill(\"red\").frame(width: 60, height: 40) Text(\"Hidden\") }"] {
            let animated = source(".blur(radius).animation(duration: 1, curve: \"linear\")", view)
            func still(_ radius: Int) throws -> Data { try shot(source(".blur(\(radius))", view), [(0, [:])]) }
            let start: [(time: Double, changes: [String: Value])] = [(0, [:]), (1, ["radius": .int(8)])]
            let sharp = try still(0), half = try still(4), soft = try still(8)
            XCTAssertNotEqual(sharp, half, view)
            XCTAssertNotEqual(half, soft, view)
            XCTAssertEqual(try shot(animated, start), sharp, view)
            XCTAssertEqual(try shot(animated, start + [(1.5, [:])]), half, view)
            XCTAssertEqual(try shot(animated, start + [(2, [:])]), soft, view)
        }
    }
}
