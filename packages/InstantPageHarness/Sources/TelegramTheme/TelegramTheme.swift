import Colors
import LoomUI
import PlatformServices
import SwiftSignalKit
public enum InstantPageThemeType { case light, dark }
public final class TelegramPresentationTheme: Equatable {
    public static func == (a: TelegramPresentationTheme, b: TelegramPresentationTheme) -> Bool { a === b }
    public struct Palette { public let accent: PlatformColor, blackTransparent: PlatformColor }
    public let colors = Palette(accent: PlatformColor(red: 0, green: 0.5, blue: 1, alpha: 1), blackTransparent: PlatformColor(red: 0, green: 0, blue: 0, alpha: 0.5))
    public let insantPageThemeType: InstantPageThemeType
    public init(_ type: InstantPageThemeType = .light) { insantPageThemeType = type }
}
public let theme = TelegramPresentationTheme()
public struct AppAppearance { public let presentation: TelegramPresentationTheme }
public let appearancePromise = ValuePromise<TelegramPresentationTheme>(theme, ignoreRepeated: false)
public var appearanceSignal: Signal<AppAppearance, NoError> { appearancePromise.get() |> map { AppAppearance(presentation: $0) } }
