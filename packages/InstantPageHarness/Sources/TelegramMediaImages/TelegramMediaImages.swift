import Foundation
import LoomCore
import LoomUI
import TelegramCore
public final class LoomMediaImages: LoomImageSource {
    public struct Item { public init() {} }
    public static let prefix = "media:"
    public init(fallback: LoomImageSource? = nil) {}
    public func update(_ items: [String: Item]) {}
    public func remove(_ keys: [String]) {}
    public func handles(_ name: String) -> Bool { false }
    public func appliesTransforms(_ name: String) -> Bool { false }
    public func imageSize(_ name: String, scale: CGFloat) -> CGSize? { nil }
    public func loadImage(_ name: String, size: CGSize, scale: CGFloat, update: @escaping (LoomPixelImage?, Bool) -> Void) -> LoomImageRequest? { nil }
    public func loadImage(_ name: String, size: CGSize, scale: CGFloat, options: LoomImageOptions, update: @escaping (LoomPixelImage?, Bool) -> Void) -> LoomImageRequest? { nil }
}
