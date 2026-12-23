import Foundation

final class Analytics { let policy = AnalyticsCollectionPolicy() }

public final class AnalyticsContext {
    public let scope: AnalyticsScope?
    let privacy: AnalyticsPrivacy
    let policy: AnalyticsCollectionPolicy
    weak var analytics: Analytics?

    init(analytics: Analytics, privacy: AnalyticsPrivacy, scope: AnalyticsScope?) {
        self.analytics = analytics
        self.policy = analytics.policy
        self.privacy = privacy
        self.scope = privacy == .ordinary ? scope : nil
    }

    public var isExcluded: Bool {
        return privacy != .ordinary || scope?.isExcluded == true
    }


    public func beginPresentation() -> AnalyticsPresentation {
        return AnalyticsPresentation(context: self)
    }

}

public final class AnalyticsPresentation: AnalyticsRevocable {
    private let context: AnalyticsContext
    private var active = true

    fileprivate init(context: AnalyticsContext) {
        self.context = context
        context.policy.sync {
            context.policy.setExcluded(context.isExcluded || !context.policy.accepts(context.scope), owner: ObjectIdentifier(self))
            context.scope?.observePrivacy(self)
        }
    }

    func revokeAnalytics() {
        guard active, context.isExcluded else { return }
        context.policy.setExcluded(true, owner: ObjectIdentifier(self))
    }

    public func end() {
        context.policy.sync {
            guard active else { return }
            active = false
            context.scope?.removePrivacyObserver(self)
            context.policy.setExcluded(false, owner: ObjectIdentifier(self))
        }
    }

    deinit {
        end()
    }
}

