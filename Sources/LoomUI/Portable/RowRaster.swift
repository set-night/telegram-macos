import LoomCore

public enum LoomRasterSpace {
    static let group = Value.string("row")
    static let thumb = Value.string("thumb")

    static func inRowGroup(_ e: Element) -> Bool {
        guard e.style.mask == thumb else { return false }
        var p = e.parent
        var depth = 0
        while let x = p, depth < 6 {
            if x.style.mask == group { return true }
            p = x.parent
            depth += 1
        }
        return false
    }

    static func sourceSpace(_ e: Element, window: LoomColorSpace, sRGB: LoomColorSpace, drawsRowThumbInWindowSpace: (String) -> Bool) -> LoomColorSpace? {
        guard window !== sRGB, inRowGroup(e), drawsRowThumbInWindowSpace(e.style.image) else { return nil }
        return window
    }

    static let chromaticThreshold = 24
    static let maxDeepRasterDepth = 6

    static func holdsDeepRaster<Node>(_ node: Node, depth: Int = 0, children: (Node) -> [Node], isDeep: (Node) -> Bool) -> Bool {
        if isDeep(node) { return true }
        guard depth < maxDeepRasterDepth else { return false }
        return children(node).contains { holdsDeepRaster($0, depth: depth + 1, children: children, isDeep: isDeep) }
    }

    static func isChromatic(red: Double, green: Double, blue: Double) -> Bool {
        (max(red, green, blue) - min(red, green, blue)) * 255 > Double(chromaticThreshold)
    }

    static func isChromaticRGBA(_ data: [UInt8]) -> Bool {
        var i = 0
        while i + 2 < data.count {
            let r = Int(data[i]), g = Int(data[i + 1]), b = Int(data[i + 2])
            if max(r, g, b) - min(r, g, b) > chromaticThreshold { return true }
            i += 4
        }
        return false
    }
}
