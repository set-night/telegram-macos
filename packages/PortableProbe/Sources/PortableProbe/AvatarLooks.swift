import AppKit
import PlatformServices

public final class TelegramPeerAvatars {
    private final class Look {
        let image: CGImage, icon: CGImage
        init(_ image: CGImage, icon: CGImage) { self.image = image; self.icon = icon }
    }

    private static let lookCache: NSCache<NSString, Look> = {
        let c = NSCache<NSString, Look>(); c.countLimit = 64; c.totalCostLimit = 2 * 1024 * 1024; return c
    }()

    static func lookKey(_ look: String, size: CGSize, scale: CGFloat, colors: (top: PlatformColor, bottom: PlatformColor), icon: AnyObject) -> NSString {
        let fill = [colors.top, colors.bottom].map { color -> String in
            switch color.space {
            case let .named(name): return "\(name)\(color.components)"
            case let .profile(data): return "#\(data.base64EncodedString())\(color.components)"
            }
        }.joined()
        return NSString(string: "\(Int(size.width.rounded()))x\(Int(size.height.rounded()))@\(scale)\(fill)\(ObjectIdentifier(icon))\(look)")
    }

    static func cachedLook(_ look: String, size: CGSize, scale: CGFloat, colors: (top: PlatformColor, bottom: PlatformColor), icon: CGImage, bubble: Bool, iconBox: CGSize) -> CGImage? {
        let key = lookKey(look, size: size, scale: scale, colors: colors, icon: icon)
        if let cached = lookCache.object(forKey: key) { return cached.image }
        let rendered = renderEmptyPhoto(size, type: .icon((colors.top, colors.bottom), icon: icon, iconSize: icon.backingSize.aspectFitted(iconBox), cornerRadius: nil), bubble: bubble, scale: scale)
        if let rendered { lookCache.setObject(Look(rendered, icon: icon), forKey: key, cost: rendered.bytesPerRow * rendered.height) }
        return rendered
    }
}
