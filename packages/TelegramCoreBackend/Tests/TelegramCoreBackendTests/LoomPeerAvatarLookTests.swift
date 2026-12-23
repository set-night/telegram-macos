import Foundation
import PlatformServices
@testable import TelegramCoreBackend
import XCTest

final class LoomPeerAvatarLookTests: XCTestCase {
    private final class Icon {}
    private let icon = Icon()
    private let red = PlatformColor(red: 1, green: 0, blue: 0), blue = PlatformColor(red: 0, green: 0, blue: 1)

    private func key(_ look: String = "saved", width: CGFloat = 40, scale: CGFloat = 2, top: PlatformColor? = nil, bottom: PlatformColor? = nil, icon other: Icon? = nil) -> NSString {
        TelegramPeerAvatars.lookKey(look, size: CGSize(width: width, height: 40), scale: scale, colors: (top ?? red, bottom ?? blue), icon: other ?? icon)
    }

    func testTheSameLookIsCachedOnce() {
        XCTAssertEqual(key(), key())
        XCTAssertEqual(key(width: 40.2), key())
        XCTAssertEqual(key().hash, key().hash)
    }

    func testEveryPartOfALookSeparatesItsImage() {
        let other = Icon()
        let profiles = [Data([1, 2]), Data([2, 1])].map { PlatformColor(space: .profile($0), components: [1, 0, 0, 1]) }
        let keys = [key(), key("replies"), key(width: 41), key(scale: 1), key(top: blue), key(bottom: red), key(top: blue, bottom: red), key(icon: other),
                    key(top: PlatformColor(space: .displayP3, components: red.components)), key(top: profiles[0]), key(top: profiles[1])]
        XCTAssertEqual(Set(keys).count, keys.count)
    }
}
