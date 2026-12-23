import Foundation
import LoomModelPayload

extension GLTFTextureDecoder {
    public static var platform: GLTFTextureDecoder? {
        #if canImport(ImageIO) && canImport(CoreGraphics)
        return GLTFTextureDecoder(GLTFImageIODecoder.rgba)
        #else
        return nil
        #endif
    }
}

#if canImport(ImageIO) && canImport(CoreGraphics)
import ImageIO

enum GLTFImageIODecoder {
    static let allowedTypes: Set<String> = ["public.png", "public.jpeg", "org.webmproject.webp"]

    static func rgba(_ request: GLTFTextureRequest) -> ModelPreviewPayload.Texture? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(request.data as CFData, sourceOptions),
              let type = CGImageSourceGetType(source) as String?, allowedTypes.contains(type),
              CGImageSourceGetCount(source) >= 1,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, sourceOptions) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              request.admits(width: w, height: h) else { return nil }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: false,
            kCGImageSourceThumbnailMaxPixelSize: request.maxDimension,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else { return nil }
        let (width, height) = request.fitted(width: image.width, height: image.height)
        let count = width * height * 4
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pointer = context.data else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(bytes: pointer, count: count))
    }
}
#endif
