import Foundation

struct GLTFImageHeader: Equatable {
    var width: Int
    var height: Int
    var orientationMarks: [Int] = []

    init?(_ data: Data) {
        let bytes = Bytes(data: data)
        guard let first = bytes[0] else { return nil }
        let header: GLTFImageHeader?
        switch first {
        case 0x89: header = Self.png(bytes)
        case 0xFF: header = Self.jpeg(bytes)
        case 0x52: header = Self.webp(bytes)
        default: header = nil
        }
        guard let header, header.width >= 1, header.height >= 1 else { return nil }
        self = header
    }

    private init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    func withoutOrientation(_ data: Data) -> Data {
        var data = data
        for mark in orientationMarks { data[data.startIndex + mark] = 0 }
        return data
    }

    private struct Bytes {
        let data: Data

        subscript(_ offset: Int) -> Int? {
            offset < data.count ? Int(data[data.startIndex + offset]) : nil
        }

        func big(_ offset: Int, _ count: Int) -> Int? {
            guard offset + count <= data.count else { return nil }
            return (0 ..< count).reduce(0) { $0 << 8 | Int(data[data.startIndex + offset + $1]) }
        }

        func little(_ offset: Int, _ count: Int) -> Int? {
            guard offset + count <= data.count else { return nil }
            return (0 ..< count).reversed().reduce(0) { $0 << 8 | Int(data[data.startIndex + offset + $1]) }
        }

        func matches(_ offset: Int, _ expected: [UInt8]) -> Bool {
            guard offset + expected.count <= data.count else { return false }
            return expected.indices.allSatisfy { data[data.startIndex + offset + $0] == expected[$0] }
        }
    }

    private static func png(_ bytes: Bytes) -> GLTFImageHeader? {
        guard bytes.matches(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13]), bytes.matches(12, Array("IHDR".utf8)),
              let width = bytes.big(16, 4), let height = bytes.big(20, 4) else { return nil }
        return GLTFImageHeader(width: width, height: height)
    }

    private static func jpeg(_ bytes: Bytes) -> GLTFImageHeader? {
        guard bytes.matches(0, [0xFF, 0xD8]) else { return nil }
        var header: GLTFImageHeader?
        var marks: [Int] = []
        var offset = 2
        scan: while bytes[offset] == 0xFF, let marker = bytes[offset + 1] {
            switch marker {
            case 0xFF:
                offset += 1
            case 0x01, 0xD0 ... 0xD7:
                offset += 2
            case 0xD8 ... 0xDA:
                break scan
            default:
                guard let length = bytes.big(offset + 2, 2), length >= 2 else { break scan }
                if marker == 0xE1, bytes.matches(offset + 4, Array("Exif".utf8)) { marks.append(offset + 4) }
                if 0xC0 ... 0xCF ~= marker, marker != 0xC4, marker != 0xC8, marker != 0xCC, header == nil {
                    guard let height = bytes.big(offset + 5, 2), let width = bytes.big(offset + 7, 2) else { break scan }
                    header = GLTFImageHeader(width: width, height: height)
                }
                offset += 2 + length
            }
        }
        header?.orientationMarks = marks
        return header
    }

    private static func webp(_ bytes: Bytes) -> GLTFImageHeader? {
        guard bytes.matches(0, Array("RIFF".utf8)), bytes.matches(8, Array("WEBPVP8".utf8)) else { return nil }
        switch bytes[15] {
        case 0x20:
            guard bytes.matches(23, [0x9D, 0x01, 0x2A]), let width = bytes.little(26, 2), let height = bytes.little(28, 2) else { return nil }
            return GLTFImageHeader(width: width & 0x3FFF, height: height & 0x3FFF)
        case 0x4C:
            guard bytes[20] == 0x2F, let bits = bytes.little(21, 4) else { return nil }
            return GLTFImageHeader(width: bits & 0x3FFF + 1, height: bits >> 14 & 0x3FFF + 1)
        case 0x58:
            guard let width = bytes.little(24, 3), let height = bytes.little(27, 3) else { return nil }
            return GLTFImageHeader(width: width + 1, height: height + 1)
        default:
            return nil
        }
    }
}
