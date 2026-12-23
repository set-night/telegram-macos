import Foundation
import LoomCore

enum LoomShaderTextureLimits {
    static let maxSide = 2048

    static func valid(_ width: Int, _ height: Int) -> Bool {
        (1...maxSide).contains(width) && (1...maxSide).contains(height) && width * height <= 1_048_576
    }
}

struct LoomGlyphAtlasGrid {
    struct Bounds {
        private var minX: CGFloat = 0, maxX: CGFloat = 0, minY: CGFloat = 0, maxY: CGFloat = 0

        mutating func include(_ metrics: LoomLineMetrics, ink: CGRect) {
            minX = min(minX, ink.isNull ? 0 : ink.minX)
            maxX = max(maxX, metrics.width, ink.isNull ? 0 : ink.maxX)
            minY = min(minY, -metrics.descent, ink.isNull ? 0 : ink.minY)
            maxY = max(maxY, metrics.ascent, ink.isNull ? 0 : ink.maxY)
        }

        func grid(count: Int, scale: CGFloat) -> LoomGlyphAtlasGrid? {
            func pixels(_ extent: CGFloat) -> Int? {
                let value = ((extent + 1) * scale).rounded(.up)
                guard value > 0, value <= CGFloat(LoomShaderTextureLimits.maxSide) else { return nil }
                return Int(value)
            }
            guard let left = pixels(-minX), let right = pixels(maxX),
                  let top = pixels(maxY), let bottom = pixels(-minY) else { return nil }
            return LoomGlyphAtlasGrid(count: count, width: left + right, height: top + bottom, origin: (left, top))
        }
    }

    let columns: Int
    let rows: Int
    let cellPixels: (width: Int, height: Int)
    let originPixels: (x: Int, y: Int)

    var pixelWidth: Int { columns * cellPixels.width }
    var pixelHeight: Int { rows * cellPixels.height }

    init?(count: Int, width: Int, height: Int, origin: (Int, Int)) {
        guard count > 0, LoomShaderTextureLimits.valid(width, height) else { return nil }
        let maxColumns = min(count, LoomShaderTextureLimits.maxSide / width)
        guard count <= maxColumns * (LoomShaderTextureLimits.maxSide / height) else { return nil }
        func rowCount(_ columns: Int) -> Int { (count + columns - 1) / columns }
        func fits(_ columns: Int) -> Bool { LoomShaderTextureLimits.valid(columns * width, rowCount(columns) * height) }
        let preferred = min(maxColumns, 16)
        if fits(preferred) {
            columns = preferred
        } else {
            let options = (1...maxColumns).reversed().lazy.filter(fits)
            guard let best = options.min(by: { $0 * rowCount($0) < $1 * rowCount($1) }) else { return nil }
            columns = best
        }
        rows = rowCount(columns)
        cellPixels = (width, height)
        originPixels = origin
    }

    func origin(at i: Int) -> (x: Int, y: Int) {
        (i % columns * cellPixels.width + originPixels.x, i / columns * cellPixels.height + originPixels.y)
    }

    func cell(at i: Int, scale: CGFloat) -> LoomAtlasCell {
        let w = Float(pixelWidth), h = Float(pixelHeight)
        let size = (Float(cellPixels.width) / Float(scale), Float(cellPixels.height) / Float(scale))
        let offset = (size.0 / 2 - Float(originPixels.x) / Float(scale), size.1 / 2 - Float(originPixels.y) / Float(scale))
        let x = i % columns * cellPixels.width, y = i / columns * cellPixels.height
        return LoomAtlasCell(uv: [Float(x) / w, Float(y) / h, Float(cellPixels.width) / w, Float(cellPixels.height) / h], size: size, offset: offset)
    }

    func outline(at i: Int, rect: CGRect, width: Int, height: Int) -> LoomAtlasCell {
        let (x, y) = origin(at: i)
        let w = Float(pixelWidth), h = Float(pixelHeight)
        return LoomAtlasCell(uv: [Float(x) / w, Float(y) / h, Float(width) / w, Float(height) / h],
                             size: (Float(rect.width), Float(rect.height)), offset: (Float(rect.midX), Float(rect.midY)))
    }
}
