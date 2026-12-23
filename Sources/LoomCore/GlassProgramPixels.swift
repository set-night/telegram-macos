import Foundation

public enum GlassProgramPixels {
    public static func leading(_ count: Int, of data: Data) -> [UInt8]? {
        data.count >= count ? Array(data.prefix(count)) : nil
    }
}

public extension GlassProgramContent {
    init?(bgra data: Data, width: Int, height: Int, rect: [Double]) {
        guard var bytes = GlassProgramPixels.leading(width * height * 4, of: data) else { return nil }
        for blue in stride(from: 0, to: bytes.count, by: 4) { bytes.swapAt(blue, blue + 2) }
        self.init(rgba: bytes, width: width, height: height, rect: rect)
    }
}

public extension GlassProgramMember {
    static func all(_ members: [(rounded: MetalGlassElement?, rect: [Double])], outline: (Int) -> GlassProgramOutline?) -> [GlassProgramMember]? {
        var made: [GlassProgramMember] = []
        for (index, member) in members.enumerated() {
            if let element = member.rounded {
                made.append(.rounded(element, rect: member.rect))
            } else if let outline = outline(index) {
                made.append(.path(outline))
            } else {
                return nil
            }
        }
        return made
    }
}
