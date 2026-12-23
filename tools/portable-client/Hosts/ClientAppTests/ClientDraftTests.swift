@testable import ClientApp
import Postbox
import TelegramCore
import XCTest

final class ClientDraftTests: XCTestCase {
    private let first = MessageId(peerId: PeerId(1), namespace: 0, id: 1)
    private let second = MessageId(peerId: PeerId(1), namespace: 0, id: 2)

    func testCancelEditRestoresDraftAndReply() {
        var draft = ClientMain.Draft()
        draft.text = "  Tomorrow 👋\n"
        draft.reply = (first, "Mira", "When?")
        draft.edit = (second, "Old", "Old")
        draft.text = "Updated"
        XCTAssertEqual(draft.text, "Updated")
        XCTAssertEqual(draft.edit?.preview, "Old")

        draft.closeQuote()
        XCTAssertEqual(draft.text, "  Tomorrow 👋\n")
        XCTAssertEqual(draft.reply?.id, first)
        XCTAssertNil(draft.edit)

        draft.closeQuote()
        XCTAssertNil(draft.reply)
        XCTAssertEqual(draft.text, "  Tomorrow 👋\n")
    }

    func testSpacesAroundADraftKeepItsFormatting() {
        var draft = ClientMain.Draft()
        draft.receive(ClientDraft(text: "Hi Mira", entities: [MessageTextEntity(range: 3 ..< 7, type: .Bold)]))
        draft.text = "  Hi Mira"
        draft.text = "  Hi Mira \n"
        let sent = draft.outgoing("Hi Mira")
        XCTAssertEqual(sent.text, "Hi Mira")
        XCTAssertEqual(sent.entities, [MessageTextEntity(range: 3 ..< 7, type: .Bold)])
    }

    func testMarksTypedIntoAnEditedMessageKeepItsLink() {
        let link = MessageTextEntityType.TextUrl(url: "https://example.com")
        func typed(_ steps: [(Int, String)], _ text: String) -> ClientMarkup {
            var draft = ClientMain.Draft()
            draft.change(first, preview: "", text, [MessageTextEntity(range: 6 ..< 10, type: link)])
            for (place, added) in steps {
                for (offset, letter) in added.enumerated() { draft.text.insert(letter, at: draft.text.index(draft.text.startIndex, offsetBy: place + offset)) }
            }
            let sent = draft.outgoing(draft.text)
            return ClientMarkup(sent.text, sent.entities)
        }
        let whole = typed([(0, "**"), (12, "**")], "Hello Mira")
        XCTAssertEqual(whole.text, "Hello Mira")
        XCTAssertEqual(whole.entities, [MessageTextEntity(range: 0 ..< 10, type: .Bold), MessageTextEntity(range: 6 ..< 10, type: link)])
        let parts = typed([(0, "**"), (7, "**"), (19, "**"), (24, "**")], "Hello Mira and Ada")
        XCTAssertEqual(parts.text, "Hello Mira and Ada")
        XCTAssertEqual(parts.entities, [MessageTextEntity(range: 0 ..< 5, type: .Bold), MessageTextEntity(range: 6 ..< 10, type: link), MessageTextEntity(range: 15 ..< 18, type: .Bold)])
    }

    func testPendingForwardIsSuspendedWhileEditing() {
        var draft = ClientMain.Draft()
        draft.forward = [first]
        draft.edit = (second, "Old", "Old")
        draft.text = ""
        XCTAssertFalse(draft.forwarding)

        draft.closeQuote()
        XCTAssertTrue(draft.forwarding)
        XCTAssertEqual(draft.forward, [first])
        XCTAssertEqual(draft.text, "")

        draft.closeQuote()
        XCTAssertFalse(draft.forwarding)
        XCTAssertTrue(draft.forward.isEmpty)
    }

    func testReplacingEditKeepsOriginalDraft() {
        var draft = ClientMain.Draft()
        draft.text = "Unsent"
        draft.edit = (first, "First", "First")
        draft.text = "Changed"
        draft.edit = (second, "Second", "Second")
        XCTAssertEqual(draft.text, "Second")
        draft.closeQuote()
        XCTAssertEqual(draft.text, "Unsent")
    }
}
