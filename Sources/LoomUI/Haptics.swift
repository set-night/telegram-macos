import Foundation
import LoomCore

public enum LoomHaptics {
    public static var performer: LoomHapticPerformer = LoomSystemHapticPerformer()
    public static var schedule: (Double, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    public static var presentedOverride: Bool?

    static let installed: Void = {
        LoomStandardLibrary.pluginActions["haptic.tap"] = { args, call in
            guard let view = call.origin as? LoomView else { return }
            let kind = LoomHapticKind(name: args.first?.asString)
            let timing = (args.count > 1 ? args[1].asString : nil).flatMap(LoomHapticTiming.init(rawValue:)) ?? .now
            view.playHaptic(kind, timing: timing)
        }
        LoomStandardLibrary.pluginActions["haptic.pattern"] = { args, call in
            guard let view = call.origin as? LoomView, let steps = args.first else { return }
            view.playHapticPattern(steps)
        }
    }()

    static var uptime: Double { ProcessInfo.processInfo.systemUptime }

    static func isPresented(_ view: LoomView) -> Bool {
        if let presentedOverride { return presentedOverride }
        return LoomApplicationActivity.isActive && view.loomIsVisible
    }
}

extension LoomView {
    public var hapticBudget: LoomHapticBudget {
        get { storedHapticBudget ?? LoomHapticBudget.of(trust) }
        set {
            storedHapticBudget = newValue
            hapticPlayer = nil
        }
    }

    public var hapticGate: LoomHapticGate? { hapticPlayer?.gate }

    func playHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming) {
        guard let player = LoomHapticPlayer.ready(hapticPlayer, budget: hapticBudget, host: self) else { return }
        hapticPlayer = player
        player.play(kind, timing: timing)
    }

    func playHapticPattern(_ value: Value) {
        guard let player = LoomHapticPlayer.ready(hapticPlayer, budget: hapticBudget, host: self) else { return }
        hapticPlayer = player
        player.play(pattern: value)
    }
}

extension LoomView: LoomHapticHost {
    var presentsHaptics: Bool { LoomHaptics.isPresented(self) }

    var hapticAction: LoomHapticAction {
        let runtime = self.runtime
        return LoomHapticAction(isHandled: runtime.isHandlingDirectInput, count: runtime.userActions, age: LoomHaptics.uptime - runtime.userActionUptime)
    }

    var hapticTime: Double { LoomHaptics.uptime }

    func performHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming) { LoomHaptics.performer.perform(kind, timing: timing) }
    func scheduleHaptic(after delay: Double, _ work: @escaping () -> Void) { LoomHaptics.schedule(delay, work) }
}
