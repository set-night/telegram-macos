import LockdownMode
import LoomAppKit
public var lockdownConfirmation: (Window, String, @escaping (Bool) -> Void) -> Void = { _, _, answer in answer(false) }
public func confirmLockdownCategory(for window: Window, category: LockdownMode.Category, scope: LockdownMode.Scope = .baseline, title: String, information: String, action: String, blockedInformation: String, useLoomCaption _: Bool = true, completion: @escaping (Bool) -> Void) {
    LockdownMode.authorize(category, scope: scope, confirm: { lockdownConfirmation(window, information, $0) }, blocked: {}, completion: completion)
}
