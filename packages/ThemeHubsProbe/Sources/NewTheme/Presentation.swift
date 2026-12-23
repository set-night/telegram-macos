import LoomCore; import LoomUI; import PlatformServices; import Colors; import FoundationUtils; import Foundation; import ColorPalette; import TelegramIconsTheme
public func averageColor(of image: LoomImage) -> PlatformColor {
    image.cgImage.flatMap { Platform.current.averageColor(of: $0, in: PlatformColorSpace(deviceColorSpace) ?? .sRGB) } ?? .black
}
public func getAverageColor(_ image: LoomImage) -> PlatformColor { serviceTint(averageColor(of: image)) }
public func getAverageColor(_ color: PlatformColor) -> PlatformColor { serviceTint(color.sRGB) }
private func serviceTint(_ color: PlatformColor) -> PlatformColor {
    let hsb = color.hsb
    return PlatformColor(hue: hsb.hue, saturation: min(1, hsb.saturation + 0.1 + 0.1 * (1 - hsb.saturation)), brightness: max(0, hsb.brightness * 0.65), alpha: 0.5)
}
func blendedThemeServiceTint(_ colors: [PlatformColor]) -> PlatformColor { getAverageColor(colors.reduce(colors.first!) { $0.blended(withFraction: 0.5, of: $1) }) }

public extension SearchTheme {
    func image(_ name: TelegramThemeImage, scale: CGFloat = System.backingScale) -> LoomPixelImage {
        guard let iconColor else { return defaultPresentationImage(LoomImageNames.named(name.rawValue)).precomposed(scale: scale) }
        return TelegramThemeHooks.shared.image(name).precomposed(iconColor.cgColor, scale: scale)
    }
}
public func installContentFilter() { CGContext.applyContentFilter = { ContentFilter.current.apply(toNative: $0) } }
