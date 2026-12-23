import Foundation
import LoomModelPayload

public struct GLTFTextureRequest {
    public static let maxSourceDimension = 16384

    public let data: Data
    public let maxDimension: Int
    public let maxSourcePixels: Int

    public func admits(width: Int, height: Int) -> Bool {
        let sides = 1 ... Self.maxSourceDimension
        return sides.contains(width) && sides.contains(height) && width * height <= maxSourcePixels
    }

    public func fitted(width: Int, height: Int) -> (width: Int, height: Int) {
        let scale = min(1, Double(maxDimension) / Double(max(width, height)))
        func side(_ length: Int) -> Int { max(1, min(maxDimension, Int((Double(length) * scale).rounded()))) }
        return (side(width), side(height))
    }
}

public struct GLTFTextureDecoder {
    let decode: (GLTFTextureRequest) -> ModelPreviewPayload.Texture?

    public init(_ decode: @escaping (GLTFTextureRequest) -> ModelPreviewPayload.Texture?) {
        self.decode = decode
    }

    public static func stills(_ decode: @escaping (Data) -> ModelPreviewPayload.Texture?) -> GLTFTextureDecoder {
        GLTFTextureDecoder { request in
            guard let header = GLTFImageHeader(request.data), request.admits(width: header.width, height: header.height),
                  let still = decode(header.withoutOrientation(request.data)),
                  still.width == header.width, still.height == header.height,
                  still.pixels.count == header.width * header.height * 4 else { return nil }
            let size = request.fitted(width: still.width, height: still.height)
            return still.scaledDown(width: size.width, height: size.height)
        }
    }

    func texture(_ request: GLTFTextureRequest) -> ModelPreviewPayload.Texture? {
        let sides = 1 ... request.maxDimension
        guard let texture = decode(request), sides.contains(texture.width), sides.contains(texture.height),
              texture.pixels.count.isMultiple(of: texture.width * 4),
              texture.pixels.count / (texture.width * 4) == texture.height else { return nil }
        return texture
    }
}

extension ModelPreviewPayload.Texture {
    func scaledDown(width: Int, height: Int) -> ModelPreviewPayload.Texture {
        guard width < self.width || height < self.height else { return self }
        func span(_ index: Int, of count: Int, over length: Int) -> Range<Int> {
            index * length / count ..< (index + 1) * length / count
        }
        let source = [UInt8](pixels)
        let columns = (0 ..< width).map { span($0, of: width, over: self.width) }
        var scaled: [UInt8] = []
        scaled.reserveCapacity(width * height * 4)
        for y in 0 ..< height {
            let rows = span(y, of: height, over: self.height)
            var sums = [Int](repeating: 0, count: width * 4)
            for row in rows {
                for (x, column) in columns.enumerated() {
                    for sourceX in column {
                        let pixel = (row * self.width + sourceX) * 4
                        for channel in 0 ..< 4 { sums[x * 4 + channel] += Int(source[pixel + channel]) }
                    }
                }
            }
            for (x, column) in columns.enumerated() {
                let count = column.count * rows.count
                for channel in 0 ..< 4 { scaled.append(UInt8((sums[x * 4 + channel] + count / 2) / count)) }
            }
        }
        return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(scaled))
    }
}
