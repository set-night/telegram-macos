import LoomCore
import LoomGeometry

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

struct LoomShaderTextureSpec: Equatable {
    enum Source: Equatable {
        case asset(String)
        case noise(UInt32, Int, Int)
        case element(String)
        case glyphs(LoomGlyphAtlasSpec)
        case values([Float], Int, Int)
    }

    enum Wrap: String {
        case clamp, `repeat`, mirror, zero
    }

    enum Filter: String {
        case linear, nearest
    }

    let source: Source
    let wrap: Wrap
    private(set) var filter: Filter
    private(set) var mipmapped = false
    private(set) var columns = 1
    private(set) var rows = 1

    init?(_ value: Value) {
        guard case let .record(fields) = value else { return nil }
        if let grid = fields["grid"] {
            guard let list = grid.asList, list.count == 2, let c = Self.whole(list[0]), let r = Self.whole(list[1]),
                  (1...256).contains(c), (1...256).contains(r) else { return nil }
            columns = c
            rows = r
        }
        guard let wrap = Wrap(rawValue: fields["wrap"]?.asString ?? "clamp") else { return nil }
        self.wrap = wrap
        let filterName = fields["filter"]?.asString ?? "linear"
        mipmapped = filterName == "trilinear"
        guard let filter = mipmapped ? Filter.linear : Filter(rawValue: filterName) else { return nil }
        self.filter = filter
        if fields["glyphs"] != nil {
            guard !mipmapped, fields["asset"] == nil, fields["noise"] == nil, fields["element"] == nil, fields["grid"] == nil, let glyphs = LoomGlyphAtlasSpec(fields) else { return nil }
            source = .glyphs(glyphs)
            return
        }
        if let values = fields["values"] {
            guard !mipmapped, fields["asset"] == nil, fields["noise"] == nil, fields["element"] == nil, fields["grid"] == nil,
                  let list = values.asList, let (width, height) = Self.size(fields), width * height <= 65_536, list.count == width * height else { return nil }
            var numbers: [Float] = []
            numbers.reserveCapacity(list.count)
            for item in list {
                guard let number = item.asDouble, number.isFinite else { return nil }
                numbers.append(Float(number))
            }
            source = .values(numbers, width, height)
            self.filter = .nearest
            return
        }
        switch (fields["asset"], fields["noise"], fields["element"]) {
        case let (.string(name)?, nil, nil) where !name.isEmpty && name.utf8.count <= 200:
            source = .asset(name)
        case let (nil, nil, .string(id)?) where !id.isEmpty && id.utf8.count <= 200:
            source = .element(id)
        case let (nil, seed?, nil):
            guard !mipmapped, let seed = seed.asDouble.flatMap(UInt32.init(exactly:)), let (width, height) = Self.size(fields) else { return nil }
            source = .noise(seed, width, height)
        default: return nil
        }
    }

    private static func whole(_ value: Value?) -> Int? { value?.asDouble.flatMap(Int.init(exactly:)) }

    private static func size(_ fields: LoomRecord) -> (Int, Int)? {
        guard let width = whole(fields["width"]), let height = whole(fields["height"]), valid(width, height) else { return nil }
        return (width, height)
    }

    static func valid(_ width: Int, _ height: Int) -> Bool {
        (1...2048).contains(width) && (1...2048).contains(height) && width * height <= 1_048_576
    }

    static func list(_ value: Value) -> [Self]? {
        guard case let .list(list) = value, list.count <= 2 else { return nil }
        let specs = list.compactMap(Self.init)
        return specs.count == list.count ? specs : nil
    }

    var isElement: Bool {
        if case .element = source { return true }
        return false
    }

    var isAtlas: Bool {
        if case .glyphs = source { return true }
        return false
    }

    var isShared: Bool { isAtlas || mipmapped && !isElement }

    func sharedKey(_ signature: Int) -> Int {
        var h = Hasher()
        h.combine(signature)
        h.combine(wrap)
        h.combine(filter)
        h.combine(mipmapped)
        h.combine(columns)
        h.combine(rows)
        return h.finalize()
    }
}

final class LoomTextureReservation {
    private static let lock = NSLock()
    private(set) static var allocated = 0
    private let bytes: Int

    init?(width: Int, height: Int, mipmapped: Bool = false) {
        guard LoomShaderTextureSpec.valid(width, height) else { return nil }
        let cost = width * height * (mipmapped ? 16 : 12) / 3
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard Self.allocated + cost <= 32 << 20 else { return nil }
        Self.allocated += cost
        bytes = cost
    }

    deinit {
        Self.lock.lock()
        Self.allocated -= bytes
        Self.lock.unlock()
    }
}

struct LoomShaderTextureBytes: Equatable {
    enum Format {
        case gray, float
    }

    let format: Format
    let bytes: [UInt8]
    let bytesPerRow: Int

    init?(_ source: LoomShaderTextureSpec.Source) {
        switch source {
        case let .noise(seed, width, height):
            format = .gray
            bytesPerRow = width
            var state = seed
            bytes = (0..<(width * height)).map { _ in
                state = state &* 1664525 &+ 1013904223
                return UInt8(state >> 24)
            }
        case let .values(numbers, width, _):
            format = .float
            bytesPerRow = width * 4
            var packed: [UInt8] = []
            packed.reserveCapacity(numbers.count * 4)
            for number in numbers {
                let bits = number.bitPattern
                packed.append(UInt8(truncatingIfNeeded: bits))
                packed.append(UInt8(truncatingIfNeeded: bits >> 8))
                packed.append(UInt8(truncatingIfNeeded: bits >> 16))
                packed.append(UInt8(truncatingIfNeeded: bits >> 24))
            }
            bytes = packed
        case .asset, .element, .glyphs:
            return nil
        }
    }
}
