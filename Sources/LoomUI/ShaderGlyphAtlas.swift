import Foundation
import LoomGeometry
import LoomCore

struct LoomGlyphAtlasSpec: Equatable {
    static let maxGlyphs = 256
    static let fields: Set<String> = ["glyphs", "size", "weight", "design", "features", "font", "digits", "outline", "wrap", "filter"]

    let glyphs: [String]
    let font: FontSpec
    let outline: Bool

    init?(_ fields: LoomRecord) {
        guard case let .string(text)? = fields["glyphs"], !text.isEmpty, text.utf8.count <= 4096 else { return nil }
        for key in fields.keys where !LoomGlyphAtlasSpec.fields.contains(key) { return nil }
        var seen = Set<String>()
        var list: [String] = []
        for character in text {
            let glyph = String(character)
            if seen.insert(glyph).inserted { list.append(glyph) }
        }
        guard list.count <= LoomGlyphAtlasSpec.maxGlyphs else { return nil }
        glyphs = list
        var spec = FontSpec()
        if let size = fields["size"] {
            guard let d = size.asDouble, d.isFinite, d >= 1, d <= 200 else { return nil }
            spec.size = CGFloat(d)
        }
        if let weight = fields["weight"] {
            guard case let .string(w) = weight else { return nil }
            spec.weight = w
        }
        if let style = fields["font"] {
            guard case let .string(s) = style else { return nil }
            spec.style = s
        }
        if let design = fields["design"] { spec.design = FontSpec.designCode(design) }
        if let features = fields["features"] { spec.featureSet = LoomFontFeatures.set(of: features) }
        if let digits = fields["digits"] { spec.digits = digits.isTruthy }
        font = spec
        outline = fields["outline"]?.isTruthy ?? false
    }
}

struct LoomGlyphOutlineCell {
    let glyph: String
    let path: CGPath
    let rect: CGRect
    let width: Int
    let height: Int

    init?(glyph: String, font: LoomFont, scale: CGFloat) {
        guard let (path, rect) = LoomGlyphMask.outline(glyph, font: font, scale: scale) else { return nil }
        self.rect = rect
        width = max(1, Int((rect.width * scale).rounded()))
        height = max(1, Int((rect.height * scale).rounded()))
        self.glyph = glyph
        self.path = path
    }
}

struct LoomGlyphAtlasLayout {
    let glyphs: [String]
    let lines: [LoomShapedLine]
    let outlines: [LoomGlyphOutlineCell]
    let grid: LoomGlyphAtlasGrid
    let scale: CGFloat

    var columns: Int { grid.columns }
    var cellPixels: (width: Int, height: Int) { grid.cellPixels }
    var pixelWidth: Int { grid.pixelWidth }
    var pixelHeight: Int { grid.pixelHeight }

    init?(outlines glyphs: [String], font: LoomFont, scale rawScale: CGFloat) {
        guard !glyphs.isEmpty, rawScale.isFinite else { return nil }
        let scale = max(1, min(4, rawScale))
        let cells = glyphs.compactMap { LoomGlyphOutlineCell(glyph: $0, font: font, scale: scale) }
        guard !cells.isEmpty else { return nil }
        let cellWidth = (cells.map(\.width).max() ?? 1) + 2
        let cellHeight = (cells.map(\.height).max() ?? 1) + 2
        guard let grid = LoomGlyphAtlasGrid(count: cells.count, width: cellWidth, height: cellHeight, origin: (1, 1)) else { return nil }
        self.glyphs = cells.map(\.glyph)
        lines = []
        outlines = cells
        self.grid = grid
        self.scale = scale
    }

    init?(glyphs: [String], font: LoomFont, scale rawScale: CGFloat) {
        guard !glyphs.isEmpty, rawScale.isFinite else { return nil }
        let scale = max(1, min(4, rawScale))
        var bounds = LoomGlyphAtlasGrid.Bounds()
        var lines: [LoomShapedLine] = []
        lines.reserveCapacity(glyphs.count)
        for glyph in glyphs {
            let line = LoomCoreTextBackend.line(glyph, font: font, ink: .white)
            bounds.include(line.metrics, ink: line.imageBounds)
            lines.append(line)
        }
        guard let grid = bounds.grid(count: glyphs.count, scale: scale) else { return nil }
        self.glyphs = glyphs
        self.lines = lines
        outlines = []
        self.grid = grid
        self.scale = scale
    }

    func cells() -> (byGlyph: [String: LoomAtlasCell], ordered: [LoomAtlasCell]) {
        var byGlyph: [String: LoomAtlasCell] = [:]
        var ordered: [LoomAtlasCell] = []
        for (i, glyph) in glyphs.enumerated() {
            let cell: LoomAtlasCell
            if outlines.isEmpty {
                cell = grid.cell(at: i, scale: scale)
            } else {
                let outline = outlines[i]
                cell = grid.outline(at: i, rect: outline.rect, width: outline.width, height: outline.height)
            }
            byGlyph[glyph] = cell
            ordered.append(cell)
        }
        return (byGlyph, ordered)
    }

    func render() -> CGImage? {
        guard let ctx = LoomRasterSpace.context(width: pixelWidth, height: pixelHeight) else { return nil }
        if !outlines.isEmpty {
            ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            for (i, outline) in outlines.enumerated() {
                let (x, y) = grid.origin(at: i)
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(x), y: CGFloat(y))
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -outline.rect.minX, y: -outline.rect.minY)
                ctx.addPath(outline.path)
                ctx.fillPath()
                ctx.restoreGState()
            }
            return ctx.makeImage()
        }
        ctx.setShouldSmoothFonts(false)
        ctx.setAllowsFontSubpixelPositioning(true)
        ctx.setShouldSubpixelPositionFonts(true)
        ctx.textMatrix = .identity
        ctx.scaleBy(x: scale, y: scale)
        for (i, line) in lines.enumerated() {
            let (x, y) = grid.origin(at: i)
            ctx.textPosition = CGPoint(x: CGFloat(x) / scale, y: CGFloat(pixelHeight - y) / scale)
            line.draw(in: ctx)
        }
        return ctx.makeImage()
    }
}
