import Foundation
import LoomCore
import LoomGeometry

struct LoomIconTint {
    enum Drawing: Equatable {
        case recolor(LoomColor)
        case mask(LoomColor)
        case copy
    }

    let size: CGSize
    let scale: CGFloat
    let zoom: CGFloat
    let flipsHorizontally: Bool
    let flipsVertically: Bool

    init(size: CGSize, scale: CGFloat, backingScale: @autoclosure () -> CGFloat, zoom: CGFloat = 1, flipsHorizontally: Bool = false, flipsVertically: Bool = false) {
        self.size = size
        self.scale = scale.isZero ? backingScale() : scale
        self.zoom = zoom
        self.flipsHorizontally = flipsHorizontally
        self.flipsVertically = flipsVertically
    }

    var area: CGRect { CGRect(x: 0, y: 0, width: size.width * zoom, height: size.height * zoom) }
    var isKept: Bool { zoom == 1 && size.width <= 64 && size.height <= 64 }

    func drawing(_ picture: LoomPixelImage, color: LoomColor?) -> Drawing {
        guard let color else { return .copy }
        guard !flipsVertically, !flipsHorizontally, zoom == 1,
              CGFloat(picture.width) == size.width * scale, CGFloat(picture.height) == size.height * scale else { return .mask(color) }
        return .recolor(color)
    }
}

final class LoomIconTints {
    private struct Key: Hashable {
        let source: ObjectIdentifier
        let color: LoomColor
        let width: CGFloat
        let height: CGFloat
        let scale: CGFloat
        let flipX: Bool
        let flipY: Bool
    }

    static let shared = LoomIconTints()
    static let largestImage = 64 * 1024

    private let lock = NSLock()
    private let images = LoomImageCache<Key>(byteLimit: 1024 * 1024, countLimit: 64)

    func image(_ picture: LoomPixelImage, color: LoomColor?, tint: LoomIconTint, draw: (LoomIconTint.Drawing) -> LoomPixelImage) -> LoomPixelImage {
        let key = color.flatMap { color -> Key? in
            guard tint.isKept else { return nil }
            return Key(source: ObjectIdentifier(picture), color: color, width: tint.size.width, height: tint.size.height,
                       scale: tint.scale, flipX: tint.flipsHorizontally, flipY: tint.flipsVertically)
        }
        if let key {
            lock.lock()
            let kept = images.get(key, owner: picture) ?? nil
            lock.unlock()
            if let kept { return kept }
        }
        let made = draw(tint.drawing(picture, color: color))
        if let key, made.rasterByteCount <= Self.largestImage {
            lock.lock()
            images.set(key, made, owner: picture)
            lock.unlock()
        }
        return made
    }
}
