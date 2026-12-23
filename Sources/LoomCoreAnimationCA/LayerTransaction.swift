import Foundation
import QuartzCore

public enum LoomLayerTransaction {
    public static func begin(animated: Bool = true) {
        CATransaction.begin()
        if !animated { CATransaction.setDisableActions(true) }
    }

    public static func commit() { CATransaction.commit() }
    public static func flush() { CATransaction.flush() }
    public static var actionsDisabled: Bool {
        get { CATransaction.disableActions() }
        set { CATransaction.setDisableActions(newValue) }
    }
    public static func disableActions() { CATransaction.setDisableActions(true) }
    public static func joinRunLoopCommit() { CATransaction.setValue(true, forKey: "loom.frame") }
    public static func onCompletion(_ block: @escaping () -> Void) { CATransaction.setCompletionBlock(block) }

    public static func still(_ changes: () -> Void) {
        begin(animated: false)
        changes()
        commit()
    }
}

#if (DEBUG || LOOM_BENCH) && os(macOS)
@_spi(LoomBench) public final class LoomTransactionHooks {
    fileprivate static var installed: LoomTransactionHooks?
    fileprivate let began: () -> Void
    fileprivate let committing: () -> Void
    private var observer: CFRunLoopObserver?

    private init(began: @escaping () -> Void, committing: @escaping () -> Void) {
        self.began = began
        self.committing = committing
    }

    public static var now: Double { CACurrentMediaTime() }
    public static func begin() { CATransaction.meteredBegin() }
    public static func commit() { CATransaction.meteredCommit() }

    public static func install(began: @escaping () -> Void, committing: @escaping () -> Void, waiting: @escaping () -> Void) {
        guard installed == nil else { return }
        let hooks = LoomTransactionHooks(began: began, committing: committing)
        installed = hooks
        exchange(#selector(CATransaction.begin), #selector(CATransaction.meteredBegin))
        exchange(#selector(CATransaction.commit), #selector(CATransaction.meteredCommit))
        let activities = CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue
        hooks.observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, 1_999_999) { _, _ in waiting() }
        CFRunLoopAddObserver(CFRunLoopGetMain(), hooks.observer, .commonModes)
    }

    public static func probe() -> () -> Bool {
        let layer = CALayer()
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.duration = 1
        layer.add(animation, forKey: "probe")
        return { (layer.animation(forKey: "probe")?.beginTime ?? 1) != 0 }
    }

    private static func exchange(_ original: Selector, _ metered: Selector) {
        guard let a = class_getClassMethod(CATransaction.self, original), let b = class_getClassMethod(CATransaction.self, metered) else { return }
        method_exchangeImplementations(a, b)
    }
}

extension CATransaction {
    @objc dynamic fileprivate class func meteredBegin() {
        if Thread.isMainThread { LoomTransactionHooks.installed?.began() }
        meteredBegin()
    }

    @objc dynamic fileprivate class func meteredCommit() {
        guard Thread.isMainThread, let hooks = LoomTransactionHooks.installed else { return meteredCommit() }
        hooks.committing()
    }
}
#endif
