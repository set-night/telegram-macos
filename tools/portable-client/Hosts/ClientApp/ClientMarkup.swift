import Foundation
import TelegramCore

struct ClientMarkup: Equatable {
    private(set) var text: String
    private(set) var entities: [MessageTextEntity]

    init(_ text: String, _ entities: [MessageTextEntity] = []) {
        (self.text, self.entities) = (text, entities)
        let source = text as NSString
        if source.length <= Self.limit, ComposerMarkdownScanner.mayContainMarkup(text) { read(source) }
        trim()
    }

    static func messages(_ text: String, _ entities: [MessageTextEntity]) -> [ClientMarkup] {
        let units = Array(text.utf16)
        var parts: [ClientMarkup] = [], start = 0
        while start < units.count {
            let end = Self.cut(units[start ..< min(units.count, start + longest + 64)])
            let part = Self(cutting: start ..< end, from: Self(text: text, entities: entities))
            let made = Self(part.text, part.entities)
            if !made.text.isEmpty { parts.append(made) }
            start = end
        }
        return parts
    }

    static let longest = 4096

    private static func cut(_ part: ArraySlice<UInt16>) -> Int {
        guard part.count > longest else { return part.endIndex }
        let first = part.prefix(longest)
        let lines = Set("\n\r\u{2028}\u{2029}".utf16), spaces = Set(" \t\u{a0}".utf16)
        if let gap = first.indices.dropFirst().last(where: { first[$0] == 10 && first[$0 - 1] == 10 }) { return gap + 1 }
        if let place = first.lastIndex(where: lines.contains) ?? first.lastIndex(where: spaces.contains) { return place + 1 }
        var end = part.startIndex
        for letter in String(decoding: part, as: UTF16.self) {
            guard end + letter.utf16.count <= part.startIndex + longest else { break }
            end += letter.utf16.count
        }
        return end > part.startIndex ? end : part.startIndex + longest
    }

    private init(text: String, entities: [MessageTextEntity]) { (self.text, self.entities) = (text, entities) }

    private static let limit = 16_384
    private static let kinds: [String: MessageTextEntityType] = ["`": .Code, "**": .Bold, "__": .Italic, "~~": .Strikethrough, "||": .Spoiler]

    private mutating func read(_ source: NSString) {
        let scanner = ComposerMarkdownScanner(source)
        var cursor = 0, cuts: [Range<Int>] = [], found: [MessageTextEntity] = []
        while let match = scanner.firstMatch(anchorStart: cursor, from: cursor) {
            cursor = NSMaxRange(match.range)
            guard let whole = Range(match.delimitedRange) else { continue }
            let isBlock = match.range(at: 3).location != NSNotFound
            guard var inner = Range(match.range(at: isBlock ? 3 : 8)), entities.allSatisfy({ !$0.range.overlaps(whole) || Self.holds(inner, $0.range) || Self.quotes($0, whole) }) else { continue }
            var type = Self.kinds[source.substring(with: match.range(at: isBlock ? 2 : 7))] ?? .Pre(language: nil)
            if isBlock {
                let code = Self.code(source.substring(with: NSRange(inner)))
                type = .Pre(language: code.language)
                inner = inner.lowerBound + code.start ..< inner.upperBound
            }
            if isBlock || type == .Code { entities.removeAll { $0.range.overlaps(whole) && !Self.quotes($0, whole) } }
            cuts += [whole.lowerBound ..< inner.lowerBound, inner.upperBound ..< whole.upperBound]
            found.append(MessageTextEntity(range: inner, type: type))
        }
        guard !cuts.isEmpty else { return }
        func moved(_ place: Int) -> Int { place - cuts.reduce(0) { $0 + max(0, min(place, $1.upperBound) - $1.lowerBound) } }
        let kept = NSMutableString(string: text)
        for cut in cuts.reversed() { kept.deleteCharacters(in: NSRange(cut)) }
        text = kept.substring(from: 0)
        entities = (entities + found).map { MessageTextEntity(range: moved($0.range.lowerBound) ..< moved($0.range.upperBound), type: $0.type) }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func holds(_ outer: Range<Int>, _ inner: Range<Int>) -> Bool { outer.lowerBound <= inner.lowerBound && inner.upperBound <= outer.upperBound }

    private static func quotes(_ entity: MessageTextEntity, _ range: Range<Int>) -> Bool {
        guard case .BlockQuote = entity.type else { return false }
        return holds(entity.range, range)
    }

    private static func code(_ body: String) -> (language: String?, start: Int) {
        guard let end = body.firstIndex(of: "\n") else { return (nil, 0) }
        let name = body[..<end], start = name.utf16.count + 1
        if name.isEmpty { return (nil, start) }
        let isName = name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "+-#._".contains($0)) }
        return isName && body[end...].contains { !$0.isWhitespace } ? (String(name), start) : (nil, 0)
    }

    private mutating func trim() {
        let units = Array(text.utf16), blank = Set(" \n\t\r\u{2028}\u{fffc}".utf16)
        guard let first = units.firstIndex(where: { !blank.contains($0) }), let last = units.lastIndex(where: { !blank.contains($0) }) else { return (text, entities) = ("", []) }
        self = Self(cutting: first ..< last + 1, from: self)
    }

    private init(cutting range: Range<Int>, from whole: ClientMarkup) {
        text = (whole.text as NSString).substring(with: NSRange(range))
        entities = whole.entities.compactMap { entity in
            let inside = entity.range.clamped(to: range)
            return inside.isEmpty ? nil : MessageTextEntity(range: inside.lowerBound - range.lowerBound ..< inside.upperBound - range.lowerBound, type: entity.type)
        }
    }
}
