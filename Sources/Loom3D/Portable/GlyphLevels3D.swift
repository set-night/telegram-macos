enum GlyphLevels3D {
    struct Level: Equatable {
        var width: Int
        var height: Int
        var pixels: [UInt8]
    }

    static func sizes(width: Int, height: Int) -> [(width: Int, height: Int)] {
        var sizes = [(width: width, height: height)]
        while let last = sizes.last, last.width > 1 || last.height > 1 { sizes.append((max(1, last.width / 2), max(1, last.height / 2))) }
        return sizes
    }

    static func all(width: Int, height: Int, pixels: [UInt8]) -> [Level] {
        var levels = [Level(width: width, height: height, pixels: pixels)]
        while let last = levels.last, last.width > 1 || last.height > 1 { levels.append(half(last)) }
        return levels
    }

    private static func half(_ level: Level) -> Level {
        let width = level.width, height = level.height, pixels = level.pixels
        var small = Level(width: max(1, width / 2), height: max(1, height / 2), pixels: [])
        small.pixels.reserveCapacity(small.width * small.height)
        for y in 0 ..< small.height {
            for x in 0 ..< small.width {
                let x0 = min(width - 1, x * 2), x1 = min(width - 1, x * 2 + 1), y0 = min(height - 1, y * 2), y1 = min(height - 1, y * 2 + 1)
                let sum = Int(pixels[y0 * width + x0]) + Int(pixels[y0 * width + x1]) + Int(pixels[y1 * width + x0]) + Int(pixels[y1 * width + x1])
                small.pixels.append(UInt8((sum + 2) / 4))
            }
        }
        return small
    }
}
