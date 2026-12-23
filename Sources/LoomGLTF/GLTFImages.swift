import Foundation
import LoomModelPayload

enum GLTFImages {
    static func sniff(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        let b = [UInt8](data.prefix(12))
        if b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 { return true }
        if b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF { return true }
        if b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50 { return true }
        return false
    }

    static func rgba(_ data: Data, maxDimension: Int, options: GLTFImportOptions) -> ModelPreviewPayload.Texture? {
        guard maxDimension >= 1, sniff(data) else { return nil }
        guard let decodeTexture = options.decodeTexture else {
            return GLTFTextureDecoder.rgba(data, maxDimension: maxDimension, maxSourcePixels: options.maxSourceImagePixels)
        }
        return decodeTexture(data).flatMap { fitted($0, maxDimension: maxDimension, maxSourcePixels: options.maxSourceImagePixels) }
    }

    private static func fitted(_ texture: ModelPreviewPayload.Texture, maxDimension: Int, maxSourcePixels: Int) -> ModelPreviewPayload.Texture? {
        let sides = 1 ... 16384
        guard sides.contains(texture.width), sides.contains(texture.height), texture.width * texture.height <= maxSourcePixels,
              texture.pixels.count == texture.width * texture.height * 4 else { return nil }
        let scale = Double(maxDimension) / Double(max(texture.width, texture.height))
        guard scale < 1 else { return texture }
        let width = max(1, Int((Double(texture.width) * scale).rounded()))
        let height = max(1, Int((Double(texture.height) * scale).rounded()))
        let source = [UInt8](texture.pixels)
        var pixels = Data(capacity: width * height * 4)
        for y in 0 ..< height {
            let rows = y * texture.height / height ..< (y + 1) * texture.height / height
            for x in 0 ..< width {
                let columns = x * texture.width / width ..< (x + 1) * texture.width / width
                let count = rows.count * columns.count
                for channel in 0 ..< 4 {
                    var sum = count / 2
                    for row in rows {
                        for column in columns { sum += Int(source[(row * texture.width + column) * 4 + channel]) }
                    }
                    pixels.append(UInt8(sum / count))
                }
            }
        }
        return ModelPreviewPayload.Texture(width: width, height: height, pixels: pixels)
    }
}
