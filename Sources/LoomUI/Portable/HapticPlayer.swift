import LoomCore

struct LoomHapticAction {
    let isHandled: Bool
    let count: UInt64
    let age: Double
}

protocol LoomHapticHost: AnyObject {
    var presentsHaptics: Bool { get }
    var hapticAction: LoomHapticAction { get }
    var hapticTime: Double { get }
    func performHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming)
    func scheduleHaptic(after delay: Double, _ work: @escaping () -> Void)
}

final class LoomHapticPlayer {
    private(set) var gate: LoomHapticGate
    private var pattern = 0
    private weak var host: LoomHapticHost?

    init(budget: LoomHapticBudget, host: LoomHapticHost) {
        gate = LoomHapticGate(budget: budget)
        self.host = host
    }

    static func ready(_ player: LoomHapticPlayer?, budget: @autoclosure () -> LoomHapticBudget, host: LoomHapticHost) -> LoomHapticPlayer? {
        guard host.presentsHaptics else { return nil }
        let budget = budget()
        if let player, player.gate.budget == budget { return player }
        return LoomHapticPlayer(budget: budget, host: host)
    }

    func play(_ kind: LoomHapticKind, timing: LoomHapticTiming) {
        guard let host, admitCall(host) else { return }
        tap(kind, timing: timing, on: host)
    }

    func play(pattern value: Value) {
        guard let host else { return }
        let steps = LoomHapticGate.steps(value, budget: gate.budget)
        guard !steps.isEmpty, admitCall(host) else { return }
        pattern += 1
        let current = pattern
        for step in steps {
            guard step.delay > 0 else {
                tap(step.kind, timing: .now, on: host)
                continue
            }
            host.scheduleHaptic(after: step.delay) { [weak self] in
                guard let self, self.pattern == current, let host = self.host, host.presentsHaptics else { return }
                self.tap(step.kind, timing: .now, on: host)
            }
        }
    }

    private func admitCall(_ host: LoomHapticHost) -> Bool {
        let action = host.hapticAction
        return gate.admitCall(directInput: action.isHandled, actions: action.count, actionAge: action.age)
    }

    private func tap(_ kind: LoomHapticKind, timing: LoomHapticTiming, on host: LoomHapticHost) {
        guard gate.admitTap(at: host.hapticTime) else { return }
        host.performHaptic(kind, timing: timing)
    }
}
