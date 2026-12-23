import LoomCore; import LoomUI; import PlatformServices; import Colors; import FoundationUtils; import Foundation; import ColorPalette; import TelegramIconsTheme
public func averageColor(of image: LoomImage) -> PlatformColor {
    let size = CGSize(width: 1, height: 1), context = CGContext.bitmap(size: size, scale: 1, clear: false)
    context.withFlippedContext { if let image = image.cgImage { $0.draw(image, in: size.bounds) } }
    return PlatformColor(context.colorAt(.zero))
}
public func getAverageColor(_ image: LoomImage) -> PlatformColor { serviceTint(averageColor(of: image)) }
public func getAverageColor(_ color: PlatformColor) -> PlatformColor { serviceTint(color.sRGB) }
private func serviceTint(_ color: PlatformColor) -> PlatformColor {
    let hsb = color.hsb
    return PlatformColor(hue: hsb.hue, saturation: min(1, hsb.saturation + 0.1 + 0.1 * (1 - hsb.saturation)), brightness: max(0, hsb.brightness * 0.65), alpha: 0.5)
}
func blendedThemeServiceTint(_ colors: [PlatformColor]) -> PlatformColor { getAverageColor(colors.reduce(colors.first!) { $0.blended(withFraction: 0.5, of: $1) }) }

