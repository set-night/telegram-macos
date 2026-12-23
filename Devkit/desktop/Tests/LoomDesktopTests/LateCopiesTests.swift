@testable import LoomDesktop
import CLoomHost
import LoomCompiler
import LoomCore
import XCTest

final class LateCopiesTests: XCTestCase {
    private final class Stage {
        static let size = CGSize(width: 100, height: 100)
        let painter: Painter
        private let session: LoomLayoutSession

        init(_ body: String) throws {
            let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
            let document = try LoomCompiler.compile("state on = false\nZStack { \(body) }.frame(width: 100, height: 100)")
            painter = Painter(type: type, images: images, document: document)
            painter.changingNodes = document.contentTransitionNodes
            session = LoomLayoutSession(document: document, measurer: type, trust: .app, visibleRowsOnly: true)
        }

        @discardableResult
        func draw(_ time: Double, lag: Double = 0) -> Double? {
            if time >= 0.5 { session.runtime.set("on", .bool(true)) }
            let root = session.layout(in: Self.size)
            painter.time = time
            painter.lag = lag
            return painter.paint(root, size: Self.size, background: Ink(1, 1, 1))
        }
    }

    private static var frame: () -> Void = {}

    private func shot(_ body: String, at end: Double, lag: Double = 0) throws -> Data {
        let stage = try Stage(body)
        var isFirst = true
        Self.frame = {
            for step in 0..<Int(isFirst ? end * 16 : 0) {
                stage.draw(Double(step) / 16)
                if lag > 0 { stage.draw(Double(step) / 16, lag: lag) }
            }
            isFirst = false
            stage.draw(end, lag: lag)
        }
        defer { Self.frame = {} }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(loom_host_capture(file.path, 100, 100, 1, { _, _, _, _ in LateCopiesTests.frame() }, { _, _, _, _, _, _ in }, { _, _, _, _, _ in }, { _, _, _ in }, { _ in false }))
        return try Data(contentsOf: file)
    }

    func testEveryMovingViewIsLateInADelayedCopy() throws {
        let faces = ["#ff0000", "#0000ff"].map { "Rect().fill(\"\($0)\").frame(width: 80, height: 40)" }.joined(separator: "; ")
        for body in [
            "Spinner().frame(width: 40, height: 40)",
            "InfiniteProgress(0.4).frame(width: 40, height: 40)",
            "RadialProgress(\"fetching\", progress: 0.4).color(.black).frame(width: 40, height: 40)",
            "RadialProgress(on ? \"fetching\" : \"remote\", progress: 0.4).color(.black).frame(width: 40, height: 40)",
            "StoryRing(count: 2, unseen: 1, loading: on).frame(width: 64, height: 64)",
            "StoryRing(count: 1, upload: on ? 0.9 : 0.2).frame(width: 64, height: 64)",
            "VoiceBlob(level: 0.8, animated: on).frame(width: 80, height: 80)",
            "Image(\"photo.a\").checkmark(\"photo.b\").selected(on).frame(width: 40, height: 40)",
            "Image(on ? \"photo.b\" : \"photo.a\").crossfade(0.3, hosted: true).frame(width: 40, height: 40)",
            "Text(on ? \"two\" : \"one\").font(size: 24).contentTransition(\"fade\")",
            "Text(on ? \"29\" : \"28\").font(size: 24).counter()",
            "ZStack { \(faces) }.frame(width: 80, height: 40).cube([\"progress\": on ? 1.0 : 0.0, \"direction\": \"right\", \"settle\": true])",
        ] {
            let late = try shot(body, at: 0.875, lag: 0.25)
            XCTAssertEqual(late, try shot(body, at: 0.625), body)
            XCTAssertNotEqual(late, try shot(body, at: 0.875), body)
        }
    }

    func testEveryCopyShowsTheSameTransitionWithoutADelay() throws {
        let stage = try Stage("ZStack { Image(\"box\").checkmark(\"tick\").selected(on).frame(width: 20, height: 20) }.replicate(count: 3, x: 5)")
        var marks: [Double] = []
        stage.painter.art = { name, canvas, _ in
            if name == "tick" { marks.append(canvas.alpha) }
            return true
        }
        for time in [0.0, 0.5] { stage.draw(time) }
        marks = []
        XCTAssertNotNil(stage.draw(0.55))
        XCTAssertEqual(marks.count, 3)
        XCTAssertTrue(marks.allSatisfy { $0 == marks[0] && $0 > 0 && $0 < 1 })
    }

    func testAPastStateIsShownUntilTheCopyCatchesUp() {
        var past = PastStates<Int>()
        func check(_ state: Int, _ moves: Bool, at now: Double, _ expected: (Int, Double, Bool), line: UInt = #line) {
            let shown = past.shown(state, moves: moves, late: 0.5, at: now)
            XCTAssertEqual(shown.state, expected.0, line: line)
            XCTAssertEqual(shown.time, expected.1, line: line)
            XCTAssertEqual(shown.moves, expected.2, line: line)
        }
        check(1, false, at: 0, (1, 0, false))
        check(2, true, at: 1, (1, 0.5, true))
        check(3, false, at: 1.5, (2, 1, true))
        check(3, false, at: 2, (3, 1.5, false))
        check(4, false, at: 3, (4, 2.5, false))
    }
}
