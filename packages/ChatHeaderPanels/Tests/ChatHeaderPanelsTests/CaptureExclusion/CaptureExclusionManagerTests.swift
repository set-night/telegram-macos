import ChatHeaderPanels
import PlatformServices
import XCTest

final class CaptureExclusionManagerTests: XCTestCase {
    private final class Window: PlatformWindow {
        var height: CGFloat = 300
        var updates: [CGRect?] = []
        func setCaptureExclusion(_ rect: CGRect?) -> Bool { updates.append(rect); return true }
        let isKeyWindow = true
        let canBecomeKey = true
        let windowNumber = 1
        let backingScaleFactor: CGFloat = 2
        let visibleScreenFrame: CGRect? = nil
        let contentHost: PlatformHost? = nil
        let pointerLocation: CGPoint = .zero
        let isExposed = true
        func hasFocus(in host: PlatformHost) -> Bool { false }
        func orderFrontRegardless() {}
        func convertToScreen(_ rect: CGRect) -> CGRect { rect }
        func convertFromScreen(_ rect: CGRect) -> CGRect { rect }
        func host(at point: CGPoint) -> PlatformHost? { nil }
    }

    private final class View: PlatformCaptureSource {
        weak var window: Window?
        var frame = CGRect(x: 10, y: 20, width: 80, height: 40)
        var changed: (() -> Void)?

        init(_ window: Window) { self.window = window }

        func captureFrame(in target: PlatformWindow) -> (frame: CGRect, windowHeight: CGFloat)? {
            guard let window, window === target else { return nil }
            return (frame, window.height)
        }

        func observeCaptureFrame(in window: PlatformWindow, _ changed: @escaping () -> Void) -> PlatformObservation {
            self.changed = changed
            return PlatformBlockObservation { [weak self] in self?.changed = nil }
        }
    }

    private let manager = CaptureExclusionManager()

    private func flushUpdates() {
        let applied = expectation(description: "Capture updates reached the window")
        DispatchQueue.main.async { DispatchQueue.main.async { applied.fulfill() } }
        wait(for: [applied], timeout: 1)
    }

    func testResizeAndScrollUseCurrentWindowHeightAndKeepCoverageWhileDetached() throws {
        let window = Window(), view = View(window)
        let token = manager.addExclusion(for: window, view: view)
        let changed = try XCTUnwrap(view.changed)
        window.height = 375
        changed()
        view.window = nil
        changed()
        view.window = window
        view.frame.origin.y = 51.5
        changed()
        view.frame.origin.x = 18
        manager.forceReapply(for: window)
        XCTAssertTrue(window.updates.isEmpty)
        flushUpdates()
        XCTAssertEqual(window.updates, [CGRect(x: 10, y: 240, width: 80, height: 40),
                                        CGRect(x: 10, y: 315, width: 80, height: 40),
                                        CGRect(x: 10, y: 283.5, width: 80, height: 40),
                                        CGRect(x: 18, y: 283.5, width: 80, height: 40)])
        manager.removeExclusion(token, for: window)
        XCTAssertNil(view.changed)
    }

    func testRemovalReappliesTheRemainingAreaAndIgnoresQueuedChanges() throws {
        let window = Window(), left = View(window), right = View(window)
        right.frame = CGRect(x: 110, y: 10, width: 30, height: 45)
        let first = manager.addExclusion(for: window, view: left)
        let second = manager.addExclusion(for: window, view: right)
        let queued = try XCTUnwrap(left.changed)
        manager.removeExclusion(first, for: window)
        queued()
        manager.removeExclusion(second, for: window)
        flushUpdates()
        XCTAssertEqual(window.updates, [CGRect(x: 10, y: 240, width: 80, height: 40),
                                        CGRect(x: 10, y: 240, width: 130, height: 50),
                                        CGRect(x: 110, y: 245, width: 30, height: 45), nil])
        XCTAssertNil(left.changed)
        XCTAssertNil(right.changed)
    }

    func testCleanupClearsEachWindowOnceEvenIfWindowNumbersMatch() {
        let first = Window(), second = Window()
        let left = View(first), right = View(second)
        let token = manager.addExclusion(for: first, view: left)
        _ = manager.addExclusion(for: second, view: right)
        manager.removeExclusion(token, for: second)
        XCTAssertNotNil(left.changed)
        manager.cleanup()
        manager.cleanup()
        flushUpdates()
        for window in [first, second] {
            XCTAssertEqual(window.updates, [CGRect(x: 10, y: 240, width: 80, height: 40), nil])
        }
        XCTAssertNil(left.changed)
        XCTAssertNil(right.changed)
    }
}
