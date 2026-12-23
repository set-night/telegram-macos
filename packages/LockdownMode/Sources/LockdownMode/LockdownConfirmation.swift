package final class LockdownConfirmation {
    private var completion: ((Bool) -> Void)?

    package init(_ completion: @escaping (Bool) -> Void) {
        self.completion = completion
    }

    package func finish(_ confirmed: Bool, dismiss: () -> Void = {}) {
        guard let completion else { return }
        self.completion = nil
        dismiss()
        completion(confirmed)
    }

    deinit {
        completion?(false)
    }
}
