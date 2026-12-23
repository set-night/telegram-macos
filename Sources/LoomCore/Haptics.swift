public enum LoomHapticKind: String, CaseIterable {
    case generic
    case alignment
    case levelChange

    public init(name: String?) {
        self = name.flatMap(LoomHapticKind.init(rawValue:)) ?? .generic
    }
}

public enum LoomHapticTiming: String {
    case now
    case drawCompleted
}

public protocol LoomHapticPerformer: AnyObject {
    func perform(_ kind: LoomHapticKind, timing: LoomHapticTiming)
}
