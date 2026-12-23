import Foundation
import LoomCore
import LoomGeometry

extension LoomPictureSource {
    func precomposed(_ color: CGColor? = nil, flipVertical: Bool = false, flipHorizontal: Bool = false, scale: CGFloat = System.backingScale, zoom: CGFloat = 1) -> CGImage {
        let tint = LoomIconTint(size: size, scale: scale, backingScale: System.backingScale, zoom: zoom, flipsHorizontally: flipHorizontal, flipsVertically: flipVertical)
        var rect = tint.area
        guard let picture = self.picture(in: &rect) else {
            return CGContext.bitmap(size: rect.size, scale: tint.scale, clear: true).makeImage()!
        }
        return LoomIconTints.shared.image(picture, color: color, tint: tint) { drawing in
            if case let .recolor(color) = drawing { return LoomImageTransform.tinted(picture, color: color, space: deviceColorSpace) }
            let context = CGContext.bitmap(size: rect.size, scale: tint.scale, clear: true)
            context.withFlippedContext(horizontal: flipHorizontal, vertical: flipVertical) { ctx in
                ctx.interpolationQuality = .high
                guard case let .mask(color) = drawing else { ctx.draw(picture, in: rect); return }
                let mask = CGRect(origin: .zero, size: ctx.size)
                ctx.clip(to: mask, mask: picture)
                ctx.setFillColor(color)
                ctx.fill(mask)
            }
            return context.makeImage()!
        }
    }
}
