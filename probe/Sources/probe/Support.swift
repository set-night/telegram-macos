import Foundation
import LoomCore

struct LoomToolError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

enum LoomToolJSON {
    static func read(_ url: URL) throws -> Value {
        guard let value = LoomJSON.decodeUTF8(try Data(contentsOf: url), maxBytes: 64 << 20, maxNodes: 2_000_000, maxDepth: 48) else { throw LoomToolError("Invalid JSON") }
        return value
    }
}

final class Measurer: TextMeasurer {
    func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize {
        let width = CGFloat(element.style.text.utf8.count * 7)
        if maxWidth.isFinite, width > maxWidth, maxWidth > 0 {
            return CGSize(width: maxWidth, height: 16 * (width / maxWidth).rounded(.up))
        }
        return CGSize(width: width, height: 16)
    }

    func imageSize(_ element: Element) -> CGSize { CGSize(width: 20, height: 20) }
}
