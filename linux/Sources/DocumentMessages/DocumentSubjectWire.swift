import DocumentRecords
import Foundation

public enum DocumentSubjectColorSpace {
    case deviceRGB
    case named(String)
    case icc(Data)

    private enum Tag: UInt8 {
        case deviceRGB = 0
        case named = 1
        case icc = 2
    }

    public init?(wire: Data) {
        guard wire.count <= DocumentLimits.maximumColorSpaceBytes,
              let first = wire.first, let tag = Tag(rawValue: first) else { return nil }
        let payload = wire.dropFirst()
        switch tag {
        case .deviceRGB:
            guard payload.isEmpty else { return nil }
            self = .deviceRGB
        case .named:
            guard !payload.isEmpty, let name = String(data: payload, encoding: .utf8) else { return nil }
            self = .named(name)
        case .icc:
            guard !payload.isEmpty else { return nil }
            self = .icc(Data(payload))
        }
    }

    public var wire: Data? {
        switch self {
        case .deviceRGB:
            return Data([Tag.deviceRGB.rawValue])
        case let .named(name):
            let utf8 = name.utf8
            guard !utf8.isEmpty, utf8.count < DocumentLimits.maximumColorSpaceBytes else { return nil }
            return Data([Tag.named.rawValue]) + Data(utf8)
        case let .icc(profile):
            guard !profile.isEmpty, profile.count < DocumentLimits.maximumColorSpaceBytes else { return nil }
            return Data([Tag.icc.rawValue]) + profile
        }
    }
}

public enum DocumentSubjectReplyWire {
    public static func accepts(_ data: Data, layout: DocumentSurfaceLayout, maximumRowBytes: Int) -> DocumentSubject? {
        guard let metadata = DocumentRecordWire.decode(DocumentSubject.self, data: data),
              metadata.isValid,
              layout.isValid(width: metadata.width, height: metadata.height, pixelBytes: 4, format: 0x52474241),
              layout.bytesPerRow <= maximumRowBytes else { return nil }
        return metadata
    }
}
