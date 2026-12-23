import Foundation
import LoomAppKit
import XCTest
@testable import LockdownMode
@testable import InstantPageUI

final class InstantPageWebEmbedLockdownTests: XCTestCase {
    private let suite = "InstantPageWebEmbedLockdownTests-\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        LockdownMode.defaults = UserDefaults(suiteName: suite)!
        LockdownMode.isEnabled = true
    }

    override func tearDown() {
        LockdownMode.defaults.removePersistentDomain(forName: suite)
        LockdownMode.defaults = .standard
        super.tearDown()
    }

    func testNavigationFollowsTheLockdownRulesOfTheMoment() {
        final class Configuration: PlatformWebViewConfiguration {
            var ephemeral: [Bool] = []
            func enableLockdown(ephemeral: Bool) { self.ephemeral.append(ephemeral) }
        }
        let request = InstantPageHostedEmbed(url: "https://example.com", html: nil, enableScrolling: false).request { _ in }
        func answers(isLink: Bool) -> [Bool] {
            var answers: [Bool] = []
            request.decide(PlatformWebNavigation(url: URL(string: "https://example.com/next"), isLink: isLink, window: nil)) { answers.append($0) }
            return answers
        }
        for (embeds, links, page, link) in [(LockdownMode.Rule.allow, LockdownMode.Rule.allow, true, true), (.allow, .ask, true, true), (.allow, .never, true, false),
                                            (.never, .allow, false, false), (.never, .never, false, false)] {
            LockdownMode.setRule(embeds, for: .webEmbeds)
            LockdownMode.setRule(links, for: .links)
            XCTAssertEqual(answers(isLink: false), [page])
            XCTAssertEqual(answers(isLink: true), [link])
        }
        let configuration = Configuration()
        request.restrict(configuration)
        XCTAssertEqual(configuration.ephemeral, [true])
        LockdownMode.isEnabled = false
        request.restrict(configuration)
        XCTAssertEqual(configuration.ephemeral, [true])
        XCTAssertEqual(answers(isLink: true), [true])
    }

    func testOnlyAWholeHeightResizesTheEmbed() {
        var heights: [Value] = []
        let request = InstantPageHostedEmbed(url: nil, html: "", enableScrolling: false).request { heights.append($0) }
        for (event, data) in [("resize_frame", "{\"height\": 120}"), ("resize_frame", "{\"height\": \"120\"}"), ("resize_frame", "{\"height\": 1.5}"),
                              ("resize_frame", "[120]"), ("resize_frame", "{"), ("other", "{\"height\": 90}")] { request.receive(event, data) }
        XCTAssertEqual(heights, [120.0])
    }

}
