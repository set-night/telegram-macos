import Colors
import Foundation
import InstantPageRendering
import LoomCore
import LoomUI
import PlatformServices
import Postbox
import TelegramContext
import TelegramCore
import TelegramMedia
import TelegramMediaImages
struct InstantPageDrawnMedia {
    let file: TelegramMediaFile?
    func gifName(key: String) -> String? { "instant-page-gif:\(key)" }
    func item(account: Account) -> LoomMediaImages.Item { LoomMediaImages.Item() }
}
struct InstantPageSource {
    static var embeds: [String: InstantPageHostedEmbed] = [:]
    var embeds: [String: InstantPageHostedEmbed] { Self.embeds }
    let drawn: [String: InstantPageDrawnMedia] = [:], codeHighlights: [InstantPageCodeHighlight] = []
    let gallery = [InstantPageMedia(index: 0, media: TelegramMediaFile(1))]
    let audio = ["a": InstantPageMedia(index: 1, media: TelegramMediaFile(2))]
    init(page: InstantPage, webPage: TelegramMediaWebpage) {}
    func document(theme: InstantPageTheme, ring: PlatformColor) -> [String: Value] { ["dark": .bool(theme.dark)] }
    func layout(_ widths: Value, theme: InstantPageTheme) -> Value { .record(["widths": widths, "dark": .bool(theme.dark)]) }
}
final class InstantPageMediaWatcher {
    init(context: any AccountContextProtocol) {}
    func attach(_ update: @escaping (Value) -> Void) -> Int { 0 }
    func detach(_ attached: Int) {}
    func update(_ items: [String: InstantPageDrawnMedia]) {}
    func hold(_ key: String) {}
    func release(_ key: String) {}
    func toggle(_ key: String) {}
}
