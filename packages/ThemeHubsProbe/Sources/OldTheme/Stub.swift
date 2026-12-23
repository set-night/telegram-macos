import LoomCore; import LoomUI; import TelegramIconsTheme; import Foundation; import PlatformServices; import Colors
public final class TelegramThemeHooks {
    public static let shared = TelegramThemeHooks()
    public static var source: LoomImage!
    public func image(_ image: TelegramThemeImage) -> LoomImage { TelegramThemeHooks.source }
}
func defaultPresentationImage(_ image: LoomImage?) -> LoomImage { image ?? LoomImage(LoomImage(size: CGSize(width: 1, height: 1)).precomposed(scale: 1)) }
