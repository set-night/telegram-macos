import Foundation

public var uiLocalizationFunc: ((String) -> String)?

public func localizedString(_ key: String) -> String {
    uiLocalizationFunc?(key) ?? NSLocalizedString(key, comment: "")
}

public func delay(_ delay: Double, onQueue queue: DispatchQueue = .main, closure: @escaping () -> Void) {
    queue.asyncAfter(deadline: .now() + delay, execute: closure)
}
