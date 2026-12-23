import Foundation
public final class LoomFont: Hashable {
    public let fontName: String
    public let pointSize: CGFloat
    public let ascender: CGFloat
    public let descender: CGFloat
    public let leading: CGFloat
    public let capHeight: CGFloat
    public let isMonospaced: Bool

    public convenience init(name: String, size: CGFloat, ascender: CGFloat, descender: CGFloat, leading: CGFloat = 0, capHeight: CGFloat) {
        self.init(name: name, size: size, ascender: ascender, descender: descender, leading: leading, capHeight: capHeight, isMonospaced: false)
    }

    public init(name: String, size: CGFloat, ascender: CGFloat, descender: CGFloat, leading: CGFloat = 0, capHeight: CGFloat, isMonospaced: Bool) {
        fontName = name
        pointSize = size
        self.ascender = ascender
        self.descender = descender
        self.leading = leading
        self.capHeight = capHeight
        self.isMonospaced = isMonospaced
    }

    static var hasNativeBaselineReference: Bool { false }
    public var lineAscent: CGFloat { ascender }
    public var lineDescent: CGFloat { -descender }
    var baselineLineHeight: CGFloat { floor(ascender - descender) }
    var baselineCapHeight: CGFloat { capHeight }
    var baselineReferenceFont: LoomFont? { nil }

    public static func == (lhs: LoomFont, rhs: LoomFont) -> Bool {
        lhs.fontName == rhs.fontName && lhs.pointSize == rhs.pointSize && lhs.ascender == rhs.ascender && lhs.descender == rhs.descender
            && lhs.leading == rhs.leading && lhs.capHeight == rhs.capHeight && lhs.isMonospaced == rhs.isMonospaced
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(fontName)
        hasher.combine(pointSize)
        hasher.combine(isMonospaced)
    }
}
