@testable import LoomDesktop
import LoomCompiler
@testable import LoomCore
import XCTest

final class VoiceBlobTests: XCTestCase {
    private let size = CGSize(width: 100, height: 100)

    private func wakes(_ body: String, at times: [Double], reduceMotion: Bool = false) throws -> [Double?] {
        let images = try Images(icons: nil, media: nil)
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
        let session = LoomLayoutSession(document: try LoomCompiler.compile("VStack(spacing: 0) { \(body) }"), state: [:], measurer: type, environment: try Environment(nil), libraries: .standard, trust: .app,
                                        visibleRowsOnly: true, imageSizes: { images.size($0) })
        let painter = Painter(type: type, images: images, document: session.runtime.document)
        painter.reducesMotion = reduceMotion
        return times.map { time in
            painter.time = time
            return painter.paint(session.layout(in: size), size: size, background: .clear)
        }
    }

    private func blob(_ arguments: String) -> String { "VoiceBlob(\(arguments)).frame(width: 100, height: 100)" }

    func testAVisibleSpeakingBlobAsksForTheNextFrame() throws {
        XCTAssertEqual(try wakes(blob("level: 0.5, animated: true"), at: [0, 1, 60]), [VoiceBlob.frame, VoiceBlob.frame, VoiceBlob.frame])
    }

    func testAnIdleBlobAsksForNoFrames() throws {
        XCTAssertEqual(try wakes(blob("level: 0.5, animated: false"), at: [0, 1]), [nil, nil])
    }

    func testASettledCircleAsksForNoFrames() throws {
        XCTAssertEqual(try wakes(blob("level: 1, animated: true, blobs: [[0.5, 1], [0, 0], [0, 0]]"), at: [0, 0.5, 3]), [VoiceBlob.frame, VoiceBlob.frame, nil])
    }

    func testABlobOutsideTheWindowAsksForNoFrames() throws {
        let below = "Rect().frame(width: 100, height: 110); " + blob("level: 0.5, animated: true")
        XCTAssertEqual(try wakes("ScrollView { \(below) }.frame(width: 100, height: 100)", at: [0, 1]), [nil, nil])
        XCTAssertEqual(try wakes(blob("level: 0.5, animated: true") + ".hidden(true)", at: [0, 1]), [nil, nil])
    }

    func testReducedMotionAsksForNoFrames() throws {
        XCTAssertEqual(try wakes(blob("level: 0.5, animated: true"), at: [0, 1], reduceMotion: true), [nil, nil])
    }

    func testADelayedCopyShowsTheBlobAsItWas() {
        let blob = VoiceBlob(seed: 7), frames = 240, late = 30
        var shown: [[LoomVoiceBlobModel.Shape]] = []
        for frame in 0..<frames {
            let now = Double(frame) / 64
            blob.model.update(level: frame < 90 ? 0.8 : 0.1, max: 1, animated: frame >= 10 && frame < 150, ranges: .null, size: size, reduceMotion: false, at: now)
            shown.append(blob.shown(late: 0, at: now).shapes)
            let copy = blob.shown(late: Double(late) / 64, at: now)
            let expected = shown[max(0, frame - late)]
            XCTAssertEqual(copy.shapes.map(\.scale), expected.map(\.scale), "\(frame)")
            XCTAssertEqual(copy.shapes.map(\.outline), expected.map(\.outline), "\(frame)")
            if frame > 10, frame < 150 + late { XCTAssertTrue(copy.moves, "\(frame)") }
        }
        XCTAssertFalse(blob.shown(late: 0, at: Double(frames - 1) / 64).moves)
        XCTAssertFalse(blob.shown(late: Double(late) / 64, at: Double(frames - 1) / 64).moves)
    }

    func testAReplicatedBlobAsksForFramesUntilTheLastCopySettles() throws {
        let circle = blob("level: 1, animated: true, blobs: [[0.5, 1], [0, 0], [0, 0]]")
        XCTAssertEqual(try wakes("ZStack { \(circle) }.replicate(count: 2, delay: 3)", at: [0, 0.5, 3, 10]), [VoiceBlob.frame, VoiceBlob.frame, VoiceBlob.frame, nil])
    }

    private func shot(_ body: String, wait: Double = 1, state: [String: Value] = [:]) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile(body), title: "", size: size, state: state)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["blob.loom", "--wait", String(wait), "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    func testTheDocumentsReducedMotionHoldsTheBlobStill() throws {
        let body = blob("level: 0.5, animated: true") + ".opacity(env.reduceMotion ? 1 : 0.9)", still: [String: Value] = ["env.reduceMotion": .bool(true)]
        XCTAssertEqual(try shot(body, wait: 1, state: still), try shot(body, wait: 2, state: still))
        XCTAssertNotEqual(try shot(body, wait: 1), try shot(body, wait: 2))
    }

    func testTheBlobIsDrawnInItsColor() throws {
        let empty = try shot(blob("level: 1, animated: false"))
        let red = try shot(blob("level: 1, animated: true") + ".color(\"#ff0000\")")
        XCTAssertNotEqual(red, empty)
        XCTAssertNotEqual(red, try shot(blob("level: 1, animated: true") + ".color(\"#0000ff\")"))
    }

    func testSilentWavesAndFixedCirclesDoNotScheduleFrames() throws {
        let silent = blob("level: 0, animated: true, blobs: [[0, 0], [0, 1], [0, 1]]")
        let fixed = blob("level: 1, animated: true, blobs: [[0.5, 0.5], [0, 0], [0, 0]]")
        XCTAssertEqual(try wakes(silent, at: [0, 1, 60]), [nil, nil, nil])
        XCTAssertEqual(try wakes(fixed, at: [0, 0.5, 3]), [nil, nil, nil])
        XCTAssertEqual(try wakes(blob("level: 0, animated: true"), at: [0, 1]), [VoiceBlob.frame, VoiceBlob.frame])
    }
}
