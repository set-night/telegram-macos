@testable import AssistantStudio
import Foundation
import XCTest

final class SilentModel: StudioModel {
    final class Turn: StudioModelTurn { func cancel() {} }
    let label = "silent"
    func start(_ request: StudioModelRequest, sink: StudioModelSink) -> StudioModelTurn { Turn() }
}

final class SessionTests: XCTestCase {
    private let id = "assistant.test", first = "documents/main.loom", second = "tests/main.test.loom"
    private let old = "Screen {\n    Text(\"old\")\n}\n", check = "test \"old\" {\n}\n", wrong = "test \"cancelled\" {\n}\n"
    private var studio: AssistantStudio!, session: StudioDeveloperSession!, surface: StudioEditorAdapter!
    private var shown: [(path: String, text: String)] = []
    private var new: String { "Screen {\n    Text(\"" + String(repeating: "new ", count: 40) + "\")\n}\n" }

    override func setUp() {
        studio = AssistantStudio(files: [first: old, second: check])
        session = StudioDeveloperSession(studio: studio, model: SilentModel(), projectID: id)
        session.streamer.charactersPerTick = 2
        session.streamer.tick = 0.002
        session.streamer.removalPause = 0.002
        surface = StudioEditorAdapter()
        surface.onShow = { [weak self] in self?.shown.append(($0, $1)) }
        session.surface = surface
        session.open(file: first)
        XCTAssertEqual(surface.path, first)
    }

    private func wait(_ done: () -> Bool) {
        let end = Date().addingTimeInterval(10)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.002)) }
        XCTAssertTrue(done())
    }

    private func write(_ files: [String: String?]) -> Int {
        var seq = 0
        studio.call("addon_write", ["id": id, "files": files.mapValues { text -> Any in text.map { $0 as Any } ?? NSNull() }]) { seq = $0["edit_seq"] as? Int ?? 0 }
        return seq
    }

    private func streaming() -> (first: Int, second: Int) {
        let edits = (write([first: new]), write([second: wrong]))
        wait { session.streamer.writtenCharacters > 10 }
        XCTAssertEqual(session.streamer.currentPath, first)
        XCTAssertFalse(session.isBusy)
        return edits
    }

    private func expect(_ path: String, _ text: String, line: UInt = #line) {
        XCTAssertFalse(session.streamer.isStreaming, line: line)
        XCTAssertEqual(surface.path, path, line: line)
        XCTAssertEqual(surface.text, text, line: line)
        XCTAssertEqual(session.currentPath, path, line: line)
        XCTAssertEqual(studio.draftText(id, path: path), text, line: line)
    }

    func testUndoOfAQueuedFileDoesNotOpenItsCancelledText() {
        session.undo(streaming().second)
        XCTAssertEqual(studio.draftText(id, path: second), check)
        wait { !session.streamer.isStreaming }
        expect(first, new)
        XCTAssertFalse(shown.contains { $0.path == second })
    }

    func testStopAfterUndoOfAQueuedFileDoesNotOpenItsCancelledText() {
        session.undo(streaming().second)
        session.stop()
        expect(first, new)
        XCTAssertFalse(shown.contains { $0.path == second })
    }

    func testWithoutUndoTheQueuedFileOpens() {
        _ = streaming()
        wait { !session.streamer.isStreaming }
        expect(second, wrong)
    }

    func testStopWithoutUndoFinishesBothFiles() {
        _ = streaming()
        session.stop()
        expect(second, wrong)
    }

    func testUndoOfAFinishedChangeRestoresTheText() {
        let edit = write([first: new])
        wait { !session.streamer.isStreaming }
        expect(first, new)
        session.undo(edit)
        wait { !session.streamer.isStreaming }
        expect(first, old)
    }

    func testUndoOfTheFileBeingWrittenRestoresIt() {
        session.undo(streaming().first)
        wait { !session.streamer.isStreaming }
        expect(first, old)
    }

    func testUndoOfAnOldFileBeingWrittenRestoresIt() {
        let edit = write([second: wrong + String(repeating: "// more\n", count: 20)])
        wait { session.streamer.writtenCharacters > 10 }
        XCTAssertEqual(surface.path, second)
        session.undo(edit)
        wait { !session.streamer.isStreaming }
        expect(second, check)
    }

    func testUndoLetsTheOtherQueuedFilesFinish() {
        let third = "documents/third.loom"
        let edits = (write([first: new]), write([third: "third\n"]), write([second: wrong]))
        session.undo(edits.2)
        wait { !session.streamer.isStreaming }
        expect(third, "third\n")
        XCTAssertFalse(shown.contains { $0.path == second })
    }

    func testAfterUndoAFileCanBeWrittenAgain() {
        session.undo(streaming().second)
        _ = write([second: "again\n"])
        wait { !session.streamer.isStreaming }
        expect(second, "again\n")
        XCTAssertFalse(shown.contains { $0.text == wrong })
    }

    func testDeletingTheOpenFileWhileItIsWrittenLeavesTheNextOneAlone() {
        _ = write([first: new])
        wait { session.streamer.writtenCharacters > 10 }
        _ = write([first: nil])
        wait { !session.streamer.isStreaming }
        expect(second, check)
    }

    func testDeletingANewFileWhileItIsWrittenReturnsToTheOpenFile() {
        let added = "documents/added.loom"
        _ = write([added: new])
        wait { session.streamer.writtenCharacters > 10 }
        XCTAssertEqual(surface.path, added)
        _ = write([added: nil])
        wait { !session.streamer.isStreaming }
        expect(first, old)
    }

    func testDeletingAQueuedFileDoesNotOpenIt() {
        _ = streaming()
        _ = write([second: nil])
        wait { !session.streamer.isStreaming }
        expect(first, new)
        XCTAssertFalse(shown.contains { $0.path == second })
    }

    func testDeletingTheOpenFileWhileAnotherIsWrittenLetsItFinish() {
        let added = "documents/added.loom"
        _ = write([added: new])
        wait { session.streamer.writtenCharacters > 10 }
        _ = write([first: nil])
        wait { !session.streamer.isStreaming }
        expect(added, new)
    }

    func testDeletingAFinishedFileOpensTheNextOne() {
        _ = write([first: nil])
        wait { !session.streamer.isStreaming }
        expect(second, check)
    }

    func testUndoOfANewFileBeingWrittenLeavesTheOtherFileAlone() {
        let added = "documents/added.loom", edit = write([added: new])
        wait { session.streamer.writtenCharacters > 10 }
        XCTAssertEqual(surface.path, added)
        session.undo(edit)
        wait { !session.streamer.isStreaming }
        expect(first, old)
    }
}
