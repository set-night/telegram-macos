@testable import AssistantStudio
import Foundation
import LoomTools
import XCTest

class DeveloperTestCase: XCTestCase {
    var studio: AssistantStudio!, session: StudioDeveloperSession!, editor = LoomEditorView()
    private let adapter = StudioEditorAdapter()
    var main: String { studio.draftText(session.projectID ?? "", path: "documents/main.loom") ?? "" }

    func startPanel() {
        studio = AssistantStudio(files: ["documents/main.loom": "Screen {\n}\n", "tests/main.test.loom": "test \"old\" {\n}\n"])
        session = StudioDeveloperSession(studio: studio, model: SilentModel(), projectID: "assistant.unread")
        session.streamer.charactersPerTick = 24
        session.streamer.tick = 0.001
        session.streamer.removalPause = 0.001
        adapter.attach(editor, path: nil)
        session.surface = adapter
        session.open(file: "documents/main.loom")
    }

    func ok(_ result: [String: Any], file: StaticString = #filePath, line: UInt = #line) { XCTAssertEqual(result["ok"] as? Bool, true, file: file, line: line) }

    func idle(line: UInt = #line) {
        let end = Date().addingTimeInterval(20)
        while session.isBusy || session.streamer.isStreaming, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertFalse(session.streamer.isStreaming, line: line)
    }
}
