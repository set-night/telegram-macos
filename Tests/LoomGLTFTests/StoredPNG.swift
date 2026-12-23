import Foundation
import LoomGLTF
import LoomModelPayload
import LoomUI

enum StoredPNG {
    static func encode(width: Int, height: Int, pixels: [UInt8]) -> Data {
        LoomPortablePNG.encodeRGBA(width: width, height: height, pixels: pixels).map { Data($0) } ?? Data()
    }

    static func decode(_ data: Data) -> ModelPreviewPayload.Texture? {
        let bytes = [UInt8](data)
        func number(_ offset: Int) -> Int? {
            guard offset + 4 <= bytes.count else { return nil }
            return bytes[offset ..< offset + 4].reduce(0) { $0 << 8 | Int($1) }
        }
        guard let width = number(16), let height = number(20) else { return nil }
        var stream: [UInt8] = []
        var offset = 8
        while let length = number(offset), offset + 12 + length <= bytes.count {
            let type = String(decoding: bytes[offset + 4 ..< offset + 8], as: UTF8.self)
            if type == "IDAT" { stream += bytes[offset + 8 ..< offset + 8 + length] }
            if type == "IEND" { return pixels(stream, width: width, height: height) }
            offset += 12 + length
        }
        return nil
    }

    private static func pixels(_ stream: [UInt8], width: Int, height: Int) -> ModelPreviewPayload.Texture? {
        var rows: [UInt8] = []
        var offset = 2
        var isLast = false
        while !isLast {
            guard offset + 5 <= stream.count, stream[offset] < 2 else { return nil }
            isLast = stream[offset] == 1
            let length = Int(stream[offset + 1]) | Int(stream[offset + 2]) << 8
            guard offset + 5 + length <= stream.count else { return nil }
            rows += stream[offset + 5 ..< offset + 5 + length]
            offset += 5 + length
        }
        let row = width * 4 + 1
        guard rows.count == row * height else { return nil }
        let pixels = (0 ..< height).flatMap { rows[$0 * row + 1 ..< ($0 + 1) * row] }
        return ModelPreviewPayload.Texture(width: width, height: height, pixels: Data(pixels))
    }
}

extension GLTFImportOptions {
    var readingStoredPNG: GLTFImportOptions {
        var options = self
        options.textureDecoder = .stills(StoredPNG.decode)
        return options
    }
}
