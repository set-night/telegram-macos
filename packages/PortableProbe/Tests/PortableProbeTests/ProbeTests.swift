import AppKit
import PlatformServices
import Quartz
import XCTest
@testable import PortableProbe

private final class MessageRow: HostedRowItem, ChatHistoryMessageRow {
    let messages: [Message]
    init(_ id: Int) {
        messages = [Message(id: MessageId(id: Int32(id)), stableVersion: 1)]
        super.init(NSSize(width: 320, height: 0), stableId: id)
    }
    override var isSelectable: Bool { false }
}
private final class DateRow: ChatHistoryStickItem {}
private final class TopicRow: ChatHistoryStickItem {}
private final class PlainModel {}
private final class EqualRow: Equatable {
    let id: Int
    init(_ id: Int) { self.id = id }
    static func == (lhs: EqualRow, rhs: EqualRow) -> Bool { lhs.id == rhs.id }
}
private final class Approval {
    let window: ProbeWindow
    init(_ window: ProbeWindow) {
        self.window = window
        for type: PlatformEventKind in [.mouseDown, .mouseUp] {
            window.set(mouseHandler: { [weak self] _ in self == nil ? .invokeNext : .invoked }, with: self, for: type, priority: .supreme)
        }
    }
    deinit { window.removeAllHandlers(for: self) }
}

final class ProbeTests: XCTestCase {
    func testRowsCompareByStableIdOnlyWhenAsked() {
        let a = HostedRowItem(.zero, stableId: 1), b = HostedRowItem(NSSize(width: 10, height: 10), stableId: 1)
        XCTAssertTrue(a.isEqual(b))
        XCTAssertFalse((a as AnyObject).isEqual(b as AnyObject), "Objective-C collections must see two rows")
        XCTAssertTrue((a as AnyObject).isEqual(a as AnyObject))
        XCTAssertFalse(a.isEqual(HostedRowItem(.zero, stableId: 2)))
        XCTAssertTrue(a.isSelectable)
        XCTAssertFalse((MessageRow(1) as HostedRowItem).isSelectable)
        let stick = DateRow(.zero)
        XCTAssertTrue(stick.isEqual(stick) && !stick.isEqual(DateRow(.zero)))
    }

    func testStickyRowsAreFoundByClass() {
        let rows: [HostedRowItem] = [HostedRowItem(.zero, stableId: 0), DateRow(.zero), TopicRow(.zero), HostedRowItem(.zero, stableId: 3), DateRow(.zero)]
        XCTAssertEqual(ChatLoomStickyHeaderLayout.stickRows(in: rows, of: DateRow.self), [1, 4])
        XCTAssertEqual(ChatLoomStickyHeaderLayout.stickRows(in: rows, of: TopicRow.self), [2])
    }

    func testRefusedRowsKeepOneReplacementPerRow() {
        let refused = ChatLoomRefusedRows()
        let a = MessageRow(1), b = MessageRow(1)
        var made: [HostedRowItem] = []
        func resolve(_ row: HostedRowItem, palette: Int = 1) -> HostedRowItem {
            refused.resolve([row], width: 320, palette: palette, isCompact: { $0 is MessageRow }, fallback: { _ in made.append(HostedRowItem(.zero, stableId: 1)); return made.last })[0]
        }
        XCTAssertTrue(refused.record(a, width: 320, palette: 1))
        let first = resolve(a)
        XCTAssertTrue(first === made.first && resolve(a) === first && made.count == 1)
        let second = resolve(b)
        XCTAssertTrue(second !== first && made.count == 2, "a new row with the same id must not get the old replacement")
        XCTAssertTrue(resolve(first) === first && resolve(first, palette: 2) === a)
    }

    func testRefusedRowsAreReleased() {
        let refused = ChatLoomRefusedRows()
        weak var row: HostedRowItem?
        weak var replacement: HostedRowItem?
        autoreleasepool {
            let made = MessageRow(7)
            refused.record(made, width: 320, palette: 1)
            let shown = refused.resolve([made], width: 320, palette: 1, isCompact: { $0 is MessageRow }, fallback: { _ in HostedRowItem(.zero, stableId: 7) })[0]
            row = made
            replacement = shown
            XCTAssertTrue(shown !== made)
        }
        XCTAssertNil(row)
        XCTAssertNil(replacement)
    }

    func testWeakTablesTellRowsApartAndForgetThem() {
        let table = NSHashTable<MessageRow>.weakObjects()
        let kept = MessageRow(1)
        autoreleasepool {
            let gone = MessageRow(1)
            table.add(gone)
            XCTAssertTrue(table.contains(gone) && !table.contains(kept))
            table.add(kept)
            XCTAssertEqual(table.allObjects.count, 2)
        }
        XCTAssertEqual(table.allObjects.map(ObjectIdentifier.init), [ObjectIdentifier(kept)])
        table.remove(kept)
        XCTAssertTrue(table.allObjects.isEmpty)
    }

    func testPlainModelsLiveInViewAndPointerTables() {
        let owners = NSMapTable<AnyObject, PlainModel>.weakToWeakObjects()
        let states = NSMapTable<PlainModel, NSString>(keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)
        let view = NSView()
        autoreleasepool {
            let model = PlainModel()
            owners.setObject(model, forKey: view)
            states.setObject("state", forKey: model)
            XCTAssertTrue(owners.object(forKey: view) === model)
            XCTAssertEqual(states.object(forKey: model), "state")
            XCTAssertNil(states.object(forKey: PlainModel()))
        }
        XCTAssertNil(owners.object(forKey: view))
        XCTAssertEqual(states.keyEnumerator().allObjects.count, 0)
    }

    func testAnEquatableSwiftClassInAWeakTable() {
        let table = NSHashTable<EqualRow>.weakObjects()
        let a = EqualRow(1), b = EqualRow(1)
        table.add(a)
        print("XCTAssert note: an Equatable Swift class is matched by equality: table \(table.contains(b)), isEqual \((a as AnyObject).isEqual(b as AnyObject)), \(ProcessInfo.processInfo.operatingSystemVersionString)")
    }

    func testAReleasedOwnerTakesItsHandlersAlong() {
        let window = ProbeWindow(), other = PlainModel()
        window.set(mouseHandler: { _ in .rejected }, with: other, for: .mouseDown)
        window.set(shortcut: "copy", with: other) { _ in .rejected }
        autoreleasepool {
            let approval = Approval(window)
            XCTAssertEqual(window.registered, 4)
            withExtendedLifetime(approval) {}
        }
        XCTAssertEqual(window.registered, 2)
        window.removeAllHandlers(for: other)
        XCTAssertEqual(window.registered, 0)
    }

    func testAnalyticsPresentationsExcludeUnderTheirOwnIdentity() throws {
        let analytics = Analytics(), policy = analytics.policy, account = PlainModel()
        policy.setOwner(account)
        policy.isEnabled = true
        let secret = AnalyticsContext(analytics: analytics, privacy: .excluded, scope: nil)
        let scope = try XCTUnwrap(policy.makeScope(owner: account, privacy: .ordinary))
        let shown = AnalyticsContext(analytics: analytics, privacy: .ordinary, scope: scope).beginPresentation()
        XCTAssertFalse(policy.hasExclusions)
        scope.exclude()
        XCTAssertTrue(policy.hasExclusions)
        shown.end()
        XCTAssertFalse(policy.hasExclusions)
        for _ in 0 ..< 2_000 {
            autoreleasepool {
                let first = secret.beginPresentation(), second = secret.beginPresentation()
                first.end()
                XCTAssertTrue(policy.hasExclusions)
                withExtendedLifetime(second) {}
            }
        }
        XCTAssertFalse(policy.hasExclusions)
    }

    func testThePreparationHoldsTheExportSlot() {
        let running = RunningExport(), preparation = RunningExport.Preparation()
        XCTAssertTrue(running.claim(preparation) && !running.claim(PlainModel()))
        running.release(PlainModel())
        XCTAssertTrue(running.session === preparation)
        running.release(preparation)
        XCTAssertNil(running.session)
    }

    func testAvatarLooksAreRenderedOnceForEveryIcon() throws {
        let colors = (top: PlatformColor(red: 1, green: 0, blue: 0), bottom: PlatformColor(red: 0, green: 0, blue: 1))
        let icon = try XCTUnwrap(solidImage(side: 8)), other = try XCTUnwrap(solidImage(side: 8))
        func look(_ icon: CGImage, side: CGFloat = 40) -> CGImage? {
            TelegramPeerAvatars.cachedLook("saved", size: CGSize(width: side, height: side), scale: 2, colors: colors, icon: icon, bubble: false, iconBox: CGSize(width: 20, height: 20))
        }
        renderedPhotos = 0
        let first = try XCTUnwrap(look(icon))
        XCTAssertTrue(look(icon) === first && renderedPhotos == 1)
        XCTAssertTrue(look(other) !== first && look(icon, side: 41) !== first && renderedPhotos == 3)
    }
}
