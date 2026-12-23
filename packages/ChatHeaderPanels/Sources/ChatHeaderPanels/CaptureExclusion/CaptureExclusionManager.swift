import CaptureRegions
import Foundation
import PlatformServices

public final class CaptureExclusionManager {
    public init() {}

    public struct Token: Hashable {
        public let id: UUID
        public init(id: UUID) {
            self.id = id
        }
    }

    private struct WindowKey: Hashable {
        let window: PlatformWindow

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.window === rhs.window }
        func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(window)) }
    }

    private struct Entry {
        weak var view: PlatformCaptureSource?
        let observation: PlatformObservation
    }

    private var regions = CaptureRegions<WindowKey, Token>()
    private var entries: [Token: Entry] = [:]

    public func addExclusion(for window: PlatformWindow, view: PlatformCaptureSource) -> Token {
        let token = Token(id: UUID())
        let observation = view.observeCaptureFrame(in: window) { [weak self, weak window] in
            guard let self, let window, self.entries[token] != nil else { return }
            self.reapply(for: window)
        }
        regions.add(token, to: WindowKey(window: window))
        entries[token] = Entry(view: view, observation: observation)
        reapply(for: window)
        return token
    }

    public func forceReapply(for window: PlatformWindow) {
        DispatchQueue.main.async {
            self.reapply(for: window)
        }
    }

    public func removeExclusion(_ token: Token, for window: PlatformWindow) {
        guard let update = regions.remove(token, from: WindowKey(window: window), bounds: bounds(in: window)) else { return }
        entries.removeValue(forKey: token)?.observation.cancel()
        perform(update, for: window)
    }

    public func cleanup() {
        for key in regions.removeAll() {
            perform(.clear, for: key.window)
        }
        for entry in entries.values {
            entry.observation.cancel()
        }
        entries.removeAll()
    }

    private func reapply(for window: PlatformWindow) {
        perform(regions.update(for: WindowKey(window: window), bounds: bounds(in: window)), for: window)
    }

    private func bounds(in window: PlatformWindow) -> [Token: CaptureRect] {
        entries.compactMapValues { entry in
            guard let (rect, height) = entry.view?.captureFrame(in: window) else { return nil }
            return CaptureRect(x: Double(rect.minX), y: Double(height - rect.maxY), width: Double(rect.width), height: Double(rect.height))
        }
    }

    private func perform(_ update: CaptureRegionUpdate, for window: PlatformWindow) {
        let frame: CGRect?
        switch update {
        case .unchanged: return
        case .clear: frame = nil
        case let .apply(rect): frame = CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
        }
        DispatchQueue.main.async { window.setCaptureExclusion(frame) }
    }
}

public protocol CaptureExclusionContextProviding: AnyObject {
    var captureExclusionManager: CaptureExclusionManager { get }
}

public func accountCaptureExclusionManager(for context: AnyObject) -> CaptureExclusionManager? {
    return (context as? CaptureExclusionContextProviding)?.captureExclusionManager
}
