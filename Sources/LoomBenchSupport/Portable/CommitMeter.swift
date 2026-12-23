#if DEBUG || LOOM_BENCH
public protocol CommitHost {
    var now: Double { get }
    func begin()
    func commit()
    func probe() -> () -> Bool
}

public final class CommitMeter {
    public private(set) var commits = 0
    public private(set) var seconds = 0.0
    public var probes = false
    private var depth = 0
    private let host: CommitHost

    public init(_ host: CommitHost) {
        self.host = host
    }

    public func begin() { depth += 1 }

    public func commit() {
        guard depth == 1 else {
            host.commit()
            depth = max(0, depth - 1)
            return
        }
        let committed = probes ? host.probe() : nil
        let start = host.now
        host.commit()
        let elapsed = host.now - start
        depth = 0
        seconds += elapsed
        if let committed, committed() { commits += 1 }
    }

    public func countImplicit() {
        guard probes, depth == 0 else { return }
        host.begin()
        let committed = host.probe()
        host.commit()
        if !committed() { commits += 1 }
    }
}
#endif
