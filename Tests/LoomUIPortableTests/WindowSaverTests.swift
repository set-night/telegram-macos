import Foundation
@testable import LoomUI
import XCTest

final class WindowSaverTests: XCTestCase {
    private var store = UserDefaults.standard
    private var suite = ""
    private var savedStore: UserDefaults?
    private var savedSchedule: ((Double, DispatchWorkItem) -> Void)?
    private var pending: [(delay: Double, work: DispatchWorkItem)] = []

    override func setUpWithError() throws {
        suite = "loom-window-saver-\(UUID().uuidString)"
        store = try XCTUnwrap(UserDefaults(suiteName: suite))
        savedStore = WindowSaver.store
        savedSchedule = WindowSaver.schedule
        WindowSaver.store = store
        WindowSaver.schedule = { [unowned self] in self.pending.append(($0, $1)) }
    }

    override func tearDown() {
        if let savedStore { WindowSaver.store = savedStore }
        if let savedSchedule { WindowSaver.schedule = savedSchedule }
        pending = []
        store.removePersistentDomain(forName: suite)
    }

    private let frame = CGRect(x: 10, y: 20, width: 300, height: 200)

    func testAnUnknownWindowKeepsItsOwnFrame() {
        let saver = WindowSaver.find(name: "main", frame: frame, isFullScreen: true)
        XCTAssertEqual(saver.requiredName, "main")
        XCTAssertEqual(saver.rect, frame)
        XCTAssertTrue(saver.isFullScreen)
        XCTAssertTrue(pending.isEmpty)
    }

    func testASavedWindowComesBackUnderItsNameOnly() {
        let saver = WindowSaver.find(name: "main", frame: frame, isFullScreen: false)
        saver.rect = CGRect(x: -5, y: 7.5, width: 640, height: 480)
        saver.isFullScreen = true
        saver.save()
        XCTAssertNil(store.data(forKey: "window_saver_main"))
        XCTAssertEqual(pending.map(\.delay), [0.5])
        pending[0].work.perform()
        XCTAssertNotNil(store.data(forKey: "window_saver_main"))
        let restored = WindowSaver.find(name: "main", frame: frame, isFullScreen: false)
        XCTAssertEqual(restored.rect, CGRect(x: -5, y: 7.5, width: 640, height: 480))
        XCTAssertEqual(restored.requiredName, "main")
        XCTAssertTrue(restored.isFullScreen)
        XCTAssertEqual(WindowSaver.find(name: "call", frame: frame, isFullScreen: false).rect, frame)
    }

    func testAWindowInMotionIsWrittenOnceWithItsLastFrame() {
        let saver = WindowSaver(name: "main", rect: frame, isFullScreen: false)
        for x in 1...3 {
            saver.rect.origin.x = CGFloat(x)
            saver.save()
        }
        XCTAssertEqual(pending.map(\.work.isCancelled), [true, true, false])
        pending[0].work.perform()
        pending[1].work.perform()
        XCTAssertNil(store.data(forKey: "window_saver_main"))
        saver.rect.origin.x = 4
        pending[2].work.perform()
        XCTAssertEqual(WindowSaver.find(name: "main", frame: .zero, isFullScreen: false).rect.origin.x, 4)
    }

    func testAClosedWindowWritesNothingLater() {
        var saver: WindowSaver? = WindowSaver(name: "main", rect: frame, isFullScreen: false)
        saver?.save()
        saver = nil
        XCTAssertTrue(pending[0].work.isCancelled)
        pending[0].work.perform()
        XCTAssertNil(store.data(forKey: "window_saver_main"))
    }

    func testDamagedAndForeignArchivesAreIgnored() throws {
        XCTAssertNil(WindowSaver.decode(Data([1, 2, 3])))
        XCTAssertNil(WindowSaver.decode(try NSKeyedArchiver.archivedData(withRootObject: "text" as NSString, requiringSecureCoding: false)))
        store.set(Data([1, 2, 3]), forKey: "window_saver_main")
        XCTAssertEqual(WindowSaver.find(name: "main", frame: frame, isFullScreen: false).rect, frame)
    }

    func testArchivesOfEarlierVersionsAreRead() throws {
        let swiftName = "YnBsaXN0MDDUAQIDBAUGGRxZJGFyY2hpdmVyWCRvYmplY3RzVCR0b3BYJHZlcnNpb25fEA9OU0tleWVkQXJjaGl2ZXKlBwgREhNVJG51bGzUCQoLDA0ODxBWJGNsYXNzXGlzRnVsbFNjcmVlblRuYW1lVHJlY3SABAmAA4ACXxAWe3s4MSwgNDJ9LCB7NDgwLCAzMjB9fVdmaXh0dXJl0hQVFhdYJGNsYXNzZXNaJGNsYXNzbmFtZaIXGF8QE1RHVUlLaXQuV2luZG93U2F2ZXJYTlNPYmplY3TRGhtUcm9vdIABEgABhqAIERskKTJESlBZYG1yd3l6fH6Xn6StuLvR2t3i5AAAAAAAAAEBAAAAAAAAAB0AAAAAAAAAAAAAAAAAAADp"
        let mangledName = "YnBsaXN0MDDUAQIDBAUGGRxZJGFyY2hpdmVyWCRvYmplY3RzVCR0b3BYJHZlcnNpb25fEA9OU0tleWVkQXJjaGl2ZXKlBwgREhNVJG51bGzUCQoLDA0ODxBWJGNsYXNzXGlzRnVsbFNjcmVlblRuYW1lVHJlY3SABAmAA4ACXxAWe3s4MSwgNDJ9LCB7NDgwLCAzMjB9fVdmaXh0dXJl0hQVFhdYJGNsYXNzZXNaJGNsYXNzbmFtZaIXGF8QGV9UdEM3VEdVSUtpdDExV2luZG93U2F2ZXJYTlNPYmplY3TRGhtUcm9vdIABEgABhqAIERskKTJESlBZYG1yd3l6fH6Xn6StuLvX4OPo6gAAAAAAAAEBAAAAAAAAAB0AAAAAAAAAAAAAAAAAAADv"
        for archive in [swiftName, mangledName] {
            let restored = try XCTUnwrap(WindowSaver.decode(try XCTUnwrap(Data(base64Encoded: archive))))
            XCTAssertEqual(restored.rect, CGRect(x: 81, y: 42, width: 480, height: 320))
            XCTAssertEqual(restored.requiredName, "fixture")
            XCTAssertTrue(restored.isFullScreen)
        }
    }
}
