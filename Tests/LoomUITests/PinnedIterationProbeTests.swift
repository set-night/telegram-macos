import AppKit
import XCTest
@testable import LoomCompiler
@testable import LoomCore
@testable import LoomUI

final class PinnedIterationProbeTests: XCTestCase {
    func testWhatIsPinnedWhenAnIterationHasTwoViews() throws {
        let source = """
        state items = []
        ScrollView {
            List(spacing: 0) {
                for item in items key item.id {
                    if item.head { Rect().fillWidth().frame(height: 30).sticky() }
                    Rect().fillWidth().frame(height: 44)
                }
            }
        }
        """
        let view = LoomView(document: try Document(data: LoomCompiler.compile(source).encoded()), frame: NSRect(x: 0, y: 0, width: 300, height: 400))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        view.runtime.set("items", .list((0..<60).map { .record(["id": .int($0), "head": .bool($0 % 10 == 0)]) }))
        view.updateNow()
        let scroll = try XCTUnwrap(view.firstScroll())
        view.scroll(scroll, by: 120)
        let row = try XCTUnwrap(view.runtime.lazyForEaches.first?.lazyRows?[0])
        let frames = row.layoutChildren.map { (($0.renderObject as? CALayer)?.frame).map { "\($0.minY)" } ?? "none" }
        print("PROBE pinned \(view.runtime.lazyForEaches.first?.pinnedRow?.dy ?? -1) views \(frames)")
    }
}
