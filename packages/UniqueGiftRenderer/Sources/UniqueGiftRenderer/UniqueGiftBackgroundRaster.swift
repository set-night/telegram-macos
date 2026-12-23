import Foundation

public struct UniqueGiftMask: Equatable {
    public let width: Int
    public let height: Int
    public let values: [UInt8]

    public init?(width: Int, height: Int, values: [UInt8]) {
        guard width > 0, height > 0, values.count == width * height else { return nil }
        (self.width, self.height, self.values) = (width, height, values)
    }

    public init?(width: Int, height: Int, alphaOf pixels: [UInt8]) {
        guard pixels.count == width * height * 4 else { return nil }
        self.init(width: width, height: height, values: stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] })
    }

    public var template: UniqueGiftPixels {
        var pixels = UniqueGiftPixels(width: width, height: height)
        for y in 0 ..< height {
            for x in 0 ..< width {
                for channel in 0 ..< 4 { pixels.bytes[y * pixels.bytesPerRow + x * 4 + channel] = values[y * width + x] }
            }
        }
        return pixels
    }
}

public struct UniqueGiftPixels: Equatable {
    public let width: Int
    public let height: Int
    public let bytesPerRow: Int
    public internal(set) var bytes: [UInt8]

    init(width: Int, height: Int) {
        (self.width, self.height, bytesPerRow) = (width, height, (width * 4 + 63) & ~63)
        bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
    }
}

public enum UniqueGiftBackgroundRaster {
    public typealias Color = SIMD3<Float>

    public static func draw(geometry: UniqueGiftBackgroundGeometry, colors: UniqueGiftColors, glyph: UniqueGiftMask?, scale: CGFloat, placeholder: Bool = false, convert: (Color) -> Color = { $0 }) -> UniqueGiftPixels? {
        let area = CGSize(width: geometry.size.width * scale, height: geometry.size.height * scale)
        guard area.width > 0, area.height > 0, area.width <= 16_384, area.height <= 16_384 else { return nil }
        var pixels = UniqueGiftPixels(width: Int(area.width.rounded(.up)), height: Int(area.height.rounded(.up)))
        let layers = UniqueGiftBackgroundLayers(geometry: geometry, colors: colors, hasGlyph: glyph != nil, placeholder: placeholder)
        let frame = CGRect(origin: CGPoint(x: 0, y: placeholder ? CGFloat(pixels.height) - area.height : 0), size: area)
        let shape = RoundedShape(frame: frame, radius: layers.cornerRadius * scale)
        let edges = Edges(frame, width: pixels.width, height: pixels.height)
        let fill = layers.fill.map { ink(convert(color($0)), 1) }
        let paints = layers.gradients.compactMap { Paint($0, glyph: glyph, scale: scale, width: pixels.width, height: pixels.height, convert: convert) }
        let width = pixels.width, stride = pixels.bytesPerRow
        var row = [Float](repeating: 1, count: width), sums = [SIMD4<Float>](repeating: .zero, count: width), bytes = pixels.bytes
        for y in 0 ..< pixels.height {
            shape.cover(y, &row)
            for x in 0 ..< width {
                guard let fill else { sums[x] = .zero; continue }
                sums[x] = fill * (placeholder && shape.radius > 0 ? row[x] : row[x] * edges.columns[x] * edges.rows[y])
            }
            for paint in paints { paint.draw(y, row, &sums) }
            var place = y * stride
            for sum in sums {
                let rounded = sum + 0.5
                bytes[place] = UInt8(rounded.z)
                bytes[place + 1] = UInt8(rounded.y)
                bytes[place + 2] = UInt8(rounded.x)
                bytes[place + 3] = UInt8(rounded.w)
                place += 4
            }
        }
        pixels.bytes = bytes
        return pixels
    }

    static func ink(_ color: Color, _ alpha: Float) -> SIMD4<Float> { SIMD4(color.clamped(lowerBound: .zero, upperBound: .one), 1) * alpha * 255 }

    static func color(_ rgb: UInt32) -> Color { Color(Float(rgb >> 16 & 0xff), Float(rgb >> 8 & 0xff), Float(rgb & 0xff)) / 255 }

    static func covers(_ range: ClosedRange<CGFloat>, _ count: Int) -> [Float] {
        (0 ..< count).map { Float(max(0, min(range.upperBound, CGFloat($0) + 1) - max(range.lowerBound, CGFloat($0)))) }
    }

    struct Edges {
        let columns: [Float]
        let rows: [Float]

        init(_ frame: CGRect, width: Int, height: Int) {
            (columns, rows) = (covers(frame.minX ... frame.maxX, width), covers(frame.minY ... frame.maxY, height))
        }
    }

    struct RoundedShape {
        let frame: CGRect
        let radius: CGFloat
        private static let samples = 16

        func cover(_ y: Int, _ row: inout [Float]) {
            guard radius > 0 else { return }
            let top = CGFloat(y), sides = covers(frame.minX ... frame.maxX, row.count), share = covers(frame.minY ... frame.maxY, y + 1)[y]
            for x in row.indices { row[x] = sides[x] * share }
            guard top < frame.minY + radius || top + 1 > frame.maxY - radius else { return }
            let reach = min(row.count, Int((radius + 1).rounded(.up)))
            for x in 0 ..< reach { row[x] = cover(x, y) }
            for x in max(reach, row.count - reach) ..< row.count { row[x] = cover(x, y) }
        }

        private func cover(_ x: Int, _ y: Int) -> Float {
            let step = 1 / CGFloat(Self.samples)
            var inside = 0
            for v in 0 ..< Self.samples {
                for u in 0 ..< Self.samples {
                    let point = CGPoint(x: CGFloat(x) + (CGFloat(u) + 0.5) * step, y: CGFloat(y) + (CGFloat(v) + 0.5) * step)
                    guard point.x > frame.minX, point.x < frame.maxX, point.y > frame.minY, point.y < frame.maxY else { continue }
                    let dx = max(frame.minX + radius - point.x, point.x - frame.maxX + radius, 0), dy = max(frame.minY + radius - point.y, point.y - frame.maxY + radius, 0)
                    if dx * dx + dy * dy <= radius * radius { inside += 1 }
                }
            }
            return Float(inside) / Float(Self.samples * Self.samples)
        }
    }

    struct Paint {
        private static let steps = 1024
        private let edges: Edges
        private let columns: [Float]
        private let rows: [Float]
        private let table: [SIMD4<Float>]
        private let pattern: UniqueGiftPattern?

        init?(_ layer: UniqueGiftGradientLayer, glyph: UniqueGiftMask?, scale: CGFloat, width: Int, height: Int, convert: (Color) -> Color) {
            let clip = CGRect(x: layer.clip.minX * scale, y: layer.clip.minY * scale, width: layer.clip.width * scale, height: layer.clip.height * scale)
            edges = Edges(clip, width: width, height: height)
            func distances(_ count: Int, _ center: CGFloat, _ radius: CGFloat) -> [Float] {
                (0 ..< count).map { let part = ((CGFloat($0) + 0.5) / scale - center) / radius; return Float(part * part) }
            }
            columns = distances(width, layer.ellipse.center.x, layer.ellipse.radii.width)
            rows = distances(height, layer.ellipse.center.y, layer.ellipse.radii.height)
            table = (0 ... Self.steps).map { Self.color(CGFloat($0) / CGFloat(Self.steps), layer.stops, convert) }
            guard let items = layer.glyphMask else {
                pattern = nil
                return
            }
            guard let glyph else { return nil }
            pattern = UniqueGiftPattern(items, glyph: glyph, scale: scale, width: width, height: height)
        }

        private static func color(_ share: CGFloat, _ stops: [UniqueGiftGradientStop], _ convert: (Color) -> Color) -> SIMD4<Float> {
            let next = stops.firstIndex { $0.location >= share } ?? stops.count - 1, last = max(0, next - 1)
            let span = stops[next].location - stops[last].location, part = Float(span > 0 ? (share - stops[last].location) / span : 1)
            let mixed = UniqueGiftBackgroundRaster.color(stops[last].rgb) * (1 - part) + UniqueGiftBackgroundRaster.color(stops[next].rgb) * part
            let alpha = Float(stops[last].alpha) * (1 - part) + Float(stops[next].alpha) * part
            return ink(convert(mixed), alpha)
        }

        func draw(_ y: Int, _ shape: [Float], _ sums: inout [SIMD4<Float>]) {
            let share = edges.rows[y], height = rows[y], start = y * columns.count
            guard share > 0 else { return }
            let columns = columns, sides = edges.columns, table = table, values = pattern?.values, steps = Float(Self.steps)
            for x in columns.indices {
                var cover = shape[x] * sides[x] * share
                if let values { cover *= values[start + x] }
                guard cover > 0 else { continue }
                let source = table[Int(min(1, (columns[x] + height).squareRoot()) * steps + 0.5)]
                if cover == 1, source.w == 255 {
                    sums[x] = source
                } else {
                    sums[x] = source * cover + sums[x] * (1 - source.w * cover / 255)
                }
            }
        }
    }
}

struct UniqueGiftPattern {
    private(set) var values: [Float]

    init(_ items: [UniqueGiftPatternItem], glyph: UniqueGiftMask, scale: CGFloat, width: Int, height: Int) {
        values = [Float](repeating: 0, count: width * height)
        for item in items {
            let columns = Self.spans(item.frame.minX * scale, item.frame.maxX * scale, glyph.width, width)
            let rows = Self.spans(item.frame.minY * scale, item.frame.maxY * scale, glyph.height, height)
            var lines = [Float](repeating: 0, count: columns.count * glyph.height)
            for line in 0 ..< glyph.height {
                for (index, span) in columns.enumerated() {
                    lines[line * columns.count + index] = span.sum { Float(glyph.values[line * glyph.width + $0]) }
                }
            }
            for row in rows {
                for (index, column) in columns.enumerated() {
                    let shown = Float(item.alpha) * row.sum { lines[$0 * columns.count + index] } / 255, place = row.place * width + column.place
                    values[place] += shown * (1 - values[place])
                }
            }
        }
    }

    struct Span {
        let place: Int
        let start: Int
        let weights: [Float]

        func sum(_ value: (Int) -> Float) -> Float {
            var sum: Float = 0
            for (offset, weight) in weights.enumerated() { sum += value(start + offset) * weight }
            return sum
        }
    }

    static func spans(_ from: CGFloat, _ to: CGFloat, _ source: Int, _ count: Int) -> [Span] {
        guard to > from else { return [] }
        let ratio = CGFloat(source) / (to - from), first = max(0, Int(from.rounded(.down))), last = min(count, Int(to.rounded(.up)))
        guard first < last else { return [] }
        return (first ..< last).map { place in
            let low = max(0, (CGFloat(place) - from) * ratio), high = min(CGFloat(source), (CGFloat(place) + 1 - from) * ratio)
            let start = min(source - 1, Int(low.rounded(.down))), end = max(start + 1, min(source, Int(high.rounded(.up))))
            return Span(place: place, start: start, weights: (start ..< end).map { Float(max(0, min(high, CGFloat($0) + 1) - max(low, CGFloat($0))) / ratio) })
        }
    }
}
