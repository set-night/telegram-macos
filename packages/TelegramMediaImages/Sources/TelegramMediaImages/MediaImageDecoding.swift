import Foundation
import FoundationUtils
import ImageDecodeXPC
import LoomCore
import LoomUI

func mediaImageOptions(maxPixelSize: CGFloat, identity: String?, complete: Bool, transform: Bool) -> ImageDecodeOptions? {
    guard maxPixelSize.isFinite, maxPixelSize >= 1, maxPixelSize <= CGFloat(ImageDecodeLimits.maximumSide) else { return nil }
    var options = ImageDecodeOptions(maxPixelSize: Int(maxPixelSize), transform: transform, incremental: !complete)
    options.sourceIdentity = complete ? identity : nil
    return options
}

func readMediaImage(_ data: Data, options: ImageDecodeOptions) -> ImageDecodeResult? {
    guard !data.isEmpty, data.count <= ImageDecodeLimits.maximumInputBytes else {
        if options.incremental { ImageDecodeCacheLookup.recordMiss() }
        return nil
    }
    let client = ImageDecodeClient.shared
    if (data.count <= ImageDecodeLimits.maximumMainThreadLookupBytes || !Thread.isMainThread) && client.isPayloadPoisoned(data) { return nil }
    return client.decodeSynchronously(data, options: options)
}

func decodeMediaThumbnail(_ data: Data?, identity: String? = nil, maxPixelSize: Int = 150) -> LoomPixelImage? {
    data.flatMap { decodeMediaImage($0, identity: identity, complete: true, maxPixelSize: CGFloat(maxPixelSize)) }
}

public func decodeMediaImage(_ data: Data, identity: String? = nil, complete: Bool, maxPixelSize: CGFloat, transform: Bool = false) -> LoomPixelImage? {
    guard let options = mediaImageOptions(maxPixelSize: maxPixelSize, identity: identity, complete: complete, transform: transform) else { return nil }
    return readMediaImage(data, options: options)?.image
}

public func decodeFullMediaImage(_ data: Data, identity: String? = nil) -> LoomPixelImage? {
    var options = ImageDecodeOptions(thumbnail: false, transform: false)
    options.sourceIdentity = identity
    return readMediaImage(data, options: options)?.image
}

func decodeDisplayImage(_ data: ImageRenderData, fitting size: CGSize, scale: CGFloat, transform: Bool = false) -> LoomPixelImage? {
    data.fullSizeData.flatMap { decodeMediaImage($0, identity: data.fullSizeIdentity, complete: data.fullSizeComplete, maxPixelSize: max(size.width, size.height) * scale, transform: transform) }
}

public func snappedToBoundingSize(_ size: CGSize, _ arguments: TransformImageArguments) -> CGSize {
    var size = size
    if abs(size.width - arguments.boundingSize.width).isLessThanOrEqualTo(CGFloat(1.0)) {
        size.width = arguments.boundingSize.width
    }
    if abs(size.height - arguments.boundingSize.height).isLessThanOrEqualTo(CGFloat(1.0)) {
        size.height = arguments.boundingSize.height
    }
    return size
}

func isOpaque(_ image: CGImage) -> Bool {
    switch image.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast:
        return true
    default:
        return false
    }
}

func prefetchNeedsThumbnail(_ data: ImageRenderData, _ arguments: TransformImageArguments? = nil) -> Bool {
    !data.fullSizeComplete || data.fullSizeData == nil || arguments?.blursBackground == true
}
