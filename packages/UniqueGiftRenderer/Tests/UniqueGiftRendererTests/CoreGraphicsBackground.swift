import CoreGraphics
import Foundation
@testable import UniqueGiftRenderer

enum CoreGraphicsBackground {
    static let colorSpace = UniqueGiftBackgroundRenderer.colorSpace

    static func color(_ rgb: UInt32, alpha: CGFloat = 1.0) -> CGColor {
        let components: [CGFloat] = [CGFloat((rgb >> 16) & 0xff) / 255.0, CGFloat((rgb >> 8) & 0xff) / 255.0, CGFloat(rgb & 0xff) / 255.0, alpha]
        return CGColor(colorSpace: colorSpace, components: components) ?? CGColor(gray: 0.0, alpha: alpha)
    }

    static func gray(_ mask: UniqueGiftMask) -> CGImage {
        let provider = CGDataProvider(data: Data(mask.values) as CFData)!
        return CGImage(width: mask.width, height: mask.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: mask.width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    static func makeImage(geometry: UniqueGiftBackgroundGeometry, colors: UniqueGiftColors, glyph: CGImage?, scale: CGFloat, colorSpace targetColorSpace: CGColorSpace? = nil, placeholder: Bool = false) -> CGImage? {
        let pixelWidth = Int(ceil(geometry.size.width * scale))
        let pixelHeight = Int(ceil(geometry.size.height * scale))
        guard pixelWidth > 0, pixelHeight > 0, let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0, space: UniqueGiftBackgroundRenderer.renderColorSpace(targetColorSpace), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return nil
        }
        context.translateBy(x: 0.0, y: placeholder ? 0.0 : CGFloat(pixelHeight))
        context.scaleBy(x: scale, y: placeholder ? scale : -scale)
        let layers = UniqueGiftBackgroundLayers(geometry: geometry, colors: colors, hasGlyph: glyph != nil, placeholder: placeholder)
        if layers.cornerRadius > 0.0 {
            context.addPath(CGPath(roundedRect: layers.bounds, cornerWidth: layers.cornerRadius, cornerHeight: layers.cornerRadius, transform: nil))
            if !placeholder { context.clip() }
        }
        if let fill = layers.fill {
            context.setFillColor(color(fill))
            if placeholder && layers.cornerRadius > 0 { context.fillPath() } else { context.fill(layers.bounds) }
        }
        for layer in layers.gradients {
            draw(layer, glyph: glyph, scale: scale, in: context)
        }
        return context.makeImage()
    }

    private static func draw(_ layer: UniqueGiftGradientLayer, glyph: CGImage?, scale: CGFloat, in context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: layer.stops.map { color($0.rgb, alpha: $0.alpha) } as CFArray, locations: layer.stops.map { $0.location }) else {
            return
        }
        context.saveGState()
        defer { context.restoreGState() }
        if let items = layer.glyphMask {
            let transform = context.ctm
            let frame = layer.clip.applying(transform).integral.intersection(CGRect(x: 0, y: 0, width: context.width, height: context.height))
            guard let glyph = glyph, let mask = makePatternMask(items: items, glyph: glyph, frame: frame, transform: transform) else {
                return
            }
            context.concatenate(transform.inverted())
            context.clip(to: frame, mask: mask)
            context.concatenate(transform)
        }
        context.clip(to: layer.clip)
        context.translateBy(x: layer.ellipse.center.x, y: layer.ellipse.center.y)
        context.scaleBy(x: layer.ellipse.radii.width, y: layer.ellipse.radii.height)
        context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0.0, endCenter: .zero, endRadius: 1.0, options: [.drawsAfterEndLocation])
    }

    private static func makePatternMask(items: [UniqueGiftPatternItem], glyph: CGImage, frame: CGRect, transform: CGAffineTransform) -> CGImage? {
        guard !frame.isEmpty, let context = CGContext(data: nil, width: Int(frame.width), height: Int(frame.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        context.interpolationQuality = .high
        context.setBlendMode(.screen)
        context.translateBy(x: -frame.minX, y: -frame.minY)
        for item in items {
            context.setAlpha(item.alpha)
            context.draw(glyph, in: item.frame.applying(transform))
        }
        return context.makeImage()
    }
}
