#if (DEBUG || LOOM_BENCH) && os(macOS)
@_spi(LoomBench) import LoomCoreAnimationCA

private struct LayerCommits: CommitHost {
    var now: Double { LoomTransactionHooks.now }
    func begin() { LoomTransactionHooks.begin() }
    func commit() { LoomTransactionHooks.commit() }
    func probe() -> () -> Bool { LoomTransactionHooks.probe() }
}

extension CommitMeter {
    public static let shared = CommitMeter(LayerCommits())

    public func install() {
        LoomTransactionHooks.install(began: { self.begin() }, committing: { self.commit() }, waiting: { self.countImplicit() })
    }
}
#endif
