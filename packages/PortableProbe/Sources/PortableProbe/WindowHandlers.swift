import AppKit
import PlatformServices

private protocol WindowHandler {
    associatedtype Order: Comparable
    var priority: HandlerPriority { get }
    var order: Order { get }
}

private extension WindowHandler {
    static func runsBefore(_ lhs: Self, _ rhs: Self) -> Bool {
        lhs.priority == rhs.priority ? lhs.order > rhs.order : lhs.priority > rhs.priority
    }
}

private final class EventHandler: WindowHandler {
    let handler: (PlatformInputEvent) -> KeyHandlerResult
    weak var object: AnyObject?
    let priority:HandlerPriority
    let modifierFlags: PlatformModifierFlags?
    let order: TimeInterval
    init(_ handler: @escaping (PlatformInputEvent) -> KeyHandlerResult, _ object: AnyObject?, _ priority: HandlerPriority, _ flags: PlatformModifierFlags?) {
        self.handler = handler
        self.object = object
        self.priority = priority
        self.modifierFlags = flags
        self.order = Date().timeIntervalSince1970
    }
}

private final class ShortcutHandler: WindowHandler {
    let handler: (PlatformInputEvent?) -> KeyHandlerResult
    weak var object: AnyObject?
    let priority: HandlerPriority
    let order: Int
    init(_ handler: @escaping (PlatformInputEvent?) -> KeyHandlerResult, _ object: AnyObject, _ priority: HandlerPriority, _ order: Int) {
        self.handler = handler
        self.object = object
        self.priority = priority
        self.order = order
    }
}

private struct ResponderObserver { weak var object: AnyObject? }

public final class ProbeWindow {
    private var copyHandlers: [(owner: Weak<AnyObject>, handler: () -> Void)] = []
    private var keyHandlers: [Int: [EventHandler]] = [:]
    private var mouseHandlers: [PlatformEventKind: [EventHandler]] = [:]
    private var shortcutHandlers: [String: [ShortcutHandler]] = [:]
    private var responders: [ResponderObserver] = []
    private var shortcutHandlerOrder = 0
    private weak var swipeOwner: AnyObject?
    private var swipe: ((NSEvent?) -> Void)?

    public var registered: Int { mouseHandlers.values.joined().count + shortcutHandlers.values.joined().count }

    public func set(mouseHandler: @escaping (PlatformInputEvent) -> KeyHandlerResult, with object: AnyObject, for type: PlatformEventKind, priority: HandlerPriority = .low) {
        if priority == .gesture { mouseHandlers[type]?.removeAll { $0.priority == priority && $0.object === object } }
        mouseHandlers[type, default: []].append(EventHandler(mouseHandler, object, priority, nil))
    }

    public func set(shortcut command: String, with object: AnyObject, priority: HandlerPriority = .low, handler: @escaping (PlatformInputEvent?) -> KeyHandlerResult) {
        shortcutHandlerOrder += 1
        shortcutHandlers[command, default: []].append(ShortcutHandler(handler, object, priority, shortcutHandlerOrder))
    }

    public func remove(shortcut command: String, object: AnyObject) {
        shortcutHandlers[command]?.removeAll { $0.object == nil || $0.object === object }
    }

    public func removeAllHandlers(for object:AnyObject) {
        copyHandlers.removeAll { $0.owner.value == nil || $0.owner.value === object }
        for command in Array(shortcutHandlers.keys) {
            remove(shortcut: command, object: object)
        }
        removeEventHandlers(for: object)
        self.responders = responders.filter {
            $0.object !== object && $0.object != nil
        }
    }

    private func removeEventHandlers(for object: AnyObject?) {
        if swipeOwner == nil || swipeOwner === object { swipe = nil }
        func shouldRemove(_ handler: EventHandler) -> Bool {
            guard let owner = handler.object else { return true }
            return owner === object
        }
        for (key, handlers) in keyHandlers where handlers.contains(where: shouldRemove) {
            keyHandlers[key] = handlers.filter { !shouldRemove($0) }
        }
        for (type, handlers) in mouseHandlers where handlers.contains(where: shouldRemove) {
            mouseHandlers[type] = handlers.filter { !shouldRemove($0) }
        }
    }
}
