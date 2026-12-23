import Foundation
import InAppSettings
import Postbox
import TelegramCore
import TelegramTheme
public struct InstantPageMedia { public let index: Int, media: Media; public init(index: Int, media: Media) { (self.index, self.media) = (index, media) } }
public final class InstantPageTheme { public let dark: Bool; init(_ dark: Bool) { self.dark = dark } }
public func instantPageThemeForType(_ type: InstantPageThemeType, settings: InstantViewAppearance) -> InstantPageTheme { InstantPageTheme(type == .dark) }
public struct InstantPageHooks { public let audioPlayer: () -> AnyObject?; public init(audioPlayer: @escaping () -> AnyObject?) { self.audioPlayer = audioPlayer }; public static var shared = InstantPageHooks(audioPlayer: { nil }) }
public struct InstantPageCodeHighlightKey: Hashable {}
public let instantPageCodeHighlightDidUpdate = Notification.Name("TelegramInstantPageCodeHighlightDidUpdate")
public final class InstantPageCodeHighlight {
    public let key = InstantPageCodeHighlightKey()
    public func removeObserver(owner: AnyObject) {}
    public func refresh(owner: AnyObject, _ completion: @escaping (Bool) -> Void) {}
}
