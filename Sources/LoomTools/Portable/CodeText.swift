import Foundation
import LoomCompiler

public enum LoomCodeLanguage {
    case loom, json, plain
}

public struct LoomCodeDiagnostic: Equatable {
    public let line: Int
    public let column: Int
    public let message: String
    public let isError: Bool

    public init(line: Int, column: Int, message: String, isError: Bool = true) {
        self.line = line
        self.column = column
        self.message = message
        self.isError = isError
    }
}

public struct LoomCodeToken: Equatable {
    public enum Kind: String {
        case keyword, view, string, number, comment, symbol, enumCase, binding, interpolation
        case library, member, state, key, literal
    }

    public let kind: Kind
    public let range: NSRange
}

enum LoomCodeText {
    static func changedLines(from old: String, to new: String) -> Set<Int> {
        struct Lines {
            let text: String
            let ends: [String.Index]

            init(_ source: String) {
                var text = source
                text.makeContiguousUTF8()
                let bytes = text.utf8
                var ends: [String.Index] = []
                var start = bytes.startIndex
                while let newline = bytes[start...].firstIndex(of: 10) {
                    ends.append(newline)
                    start = bytes.index(after: newline)
                }
                ends.append(bytes.endIndex)
                self.text = text
                self.ends = ends
            }

            var count: Int { ends.count }

            subscript(line: Int) -> Substring {
                let start = line == 0 ? text.startIndex : text.utf8.index(after: ends[line - 1])
                return text[start..<ends[line]]
            }
        }

        let before = Lines(old)
        let after = Lines(new)
        var prefix = 0
        while prefix < before.count, prefix < after.count, before[prefix] == after[prefix] { prefix += 1 }
        guard prefix < before.count || prefix < after.count else { return [] }
        var suffix = 0
        while suffix < before.count - prefix, suffix < after.count - prefix, before[before.count - 1 - suffix] == after[after.count - 1 - suffix] { suffix += 1 }
        let first = min(prefix + 1, after.count)
        let last = max(first, after.count - suffix)
        return Set(first...last)
    }

    static func imports(_ source: String, _ library: String) -> Bool {
        source.split(whereSeparator: { $0.isNewline }).contains { line in
            line.trimmingCharacters(in: .whitespaces) == "import \(library)"
        }
    }

    static func jsonCompletions(_ text: String, cursor: Int, items: [LoomCompletionItem]) -> (range: NSRange, items: [LoomCompletionItem]) {
        let ns = text as NSString
        guard cursor >= 0, cursor <= ns.length else {
            return (NSRange(location: max(0, min(cursor, ns.length)), length: 0), [])
        }
        var i = cursor
        while i > 0 {
            let unit = ns.character(at: i - 1)
            if unit == 10 || unit == 13 { break }
            i -= 1
        }
        var start: Int?
        while i < cursor {
            let unit = ns.character(at: i)
            i += 1
            if unit == 34 {
                start = start == nil ? i : nil
            } else if unit == 92, start != nil {
                i += 1
            }
        }
        guard let start else { return (NSRange(location: cursor, length: 0), []) }
        let range = NSRange(location: start, length: cursor - start)
        let prefix = ns.substring(with: range).lowercased()
        return (range, prefix.isEmpty ? items : items.filter { $0.label.lowercased().hasPrefix(prefix) })
    }

    static func classify(_ text: String, language: LoomCodeLanguage, libraries: Set<String> = []) -> [LoomCodeToken] {
        switch language {
        case .plain: return []
        case .json: return classifyJSON(text)
        case .loom: return classifyLoom(text, libraries: libraries)
        }
    }

    static func classifyLoom(_ text: String, libraries: Set<String>) -> [LoomCodeToken] {
        let ns = text as NSString
        var states = Set<String>()
        if let regex = try? NSRegularExpression(pattern: "\\bstate\\s+([A-Za-z_][A-Za-z0-9_]*)") {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) where match.numberOfRanges > 1 {
                states.insert(ns.substring(with: match.range(at: 1)))
            }
        }
        var out: [LoomCodeToken] = []
        for token in LoomSyntax.tokens(text) {
            let kind: LoomCodeToken.Kind
            switch token.kind {
            case .keyword: kind = .keyword
            case .view: kind = .view
            case .string: kind = .string
            case .interpolation: kind = .interpolation
            case .number: kind = .number
            case .comment: kind = .comment
            case .symbol: kind = .symbol
            case .enumCase:
                let end = NSMaxRange(token.range)
                let next = end < ns.length ? ns.character(at: end) : 0
                let beforeDot = token.range.location > 1 ? ns.character(at: token.range.location - 2) : 0
                let chained = (beforeDot >= 48 && beforeDot <= 57) || (beforeDot >= 65 && beforeDot <= 90) || (beforeDot >= 97 && beforeDot <= 122) || beforeDot == 95 || beforeDot == 41 || beforeDot == 34
                kind = next == 40 || chained ? .member : .enumCase
            case .binding: kind = .binding
            case .identifier:
                let name = ns.substring(with: token.range)
                let end = NSMaxRange(token.range)
                let next = end < ns.length ? ns.character(at: end) : 0
                let previous = token.range.location > 0 ? ns.character(at: token.range.location - 1) : 0
                if next == 46, libraries.contains(name) { kind = .library }
                else if previous == 46 { kind = .member }
                else if states.contains(name) { kind = .state }
                else { continue }
            }
            out.append(LoomCodeToken(kind: kind, range: token.range))
        }
        return out
    }

    static func classifyJSON(_ text: String) -> [LoomCodeToken] {
        let chars = Array(text.utf16)
        var out: [LoomCodeToken] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == 34 {
                var j = i + 1
                while j < chars.count, chars[j] != 34, chars[j] != 10 {
                    j += chars[j] == 92 ? 2 : 1
                }
                let end = j < chars.count && chars[j] == 34 ? j + 1 : min(j, chars.count)
                var k = end
                while k < chars.count, chars[k] == 32 || chars[k] == 9 { k += 1 }
                let isKey = k < chars.count && chars[k] == 58
                out.append(LoomCodeToken(kind: isKey ? .key : .string, range: NSRange(location: i, length: end - i)))
                i = end
            } else if c == 45 || (48...57).contains(c) {
                var j = i + 1
                while j < chars.count, (48...57).contains(chars[j]) || chars[j] == 46 || chars[j] == 101 || chars[j] == 69 || chars[j] == 43 || chars[j] == 45 { j += 1 }
                out.append(LoomCodeToken(kind: .number, range: NSRange(location: i, length: j - i)))
                i = j
            } else if (97...122).contains(c) {
                var j = i
                while j < chars.count, (97...122).contains(chars[j]) { j += 1 }
                let word = String(decoding: chars[i..<j], as: UTF16.self)
                if ["true", "false", "null"].contains(word) { out.append(LoomCodeToken(kind: .literal, range: NSRange(location: i, length: j - i))) }
                i = j
            } else {
                i += 1
            }
        }
        return out
    }

    static func repaint(from old: [LoomCodeToken], to new: [LoomCodeToken], edited: NSRange, delta: Int, length: Int) -> (range: NSRange, tokens: [LoomCodeToken])? {
        var prefix = 0
        while prefix < old.count && prefix < new.count && old[prefix] == new[prefix] && NSMaxRange(new[prefix].range) <= edited.location { prefix += 1 }
        var suffix = 0
        while suffix < old.count - prefix && suffix < new.count - prefix {
            let a = old[old.count - 1 - suffix], b = new[new.count - 1 - suffix]
            guard a.kind == b.kind, a.range.length == b.range.length, a.range.location + delta == b.range.location,
                  b.range.location >= NSMaxRange(edited) else { break }
            suffix += 1
        }
        var low = min(edited.location, prefix > 0 ? NSMaxRange(new[prefix - 1].range) : 0)
        var high = max(NSMaxRange(edited), new.count - suffix < new.count ? new[new.count - suffix].range.location : length)
        if prefix < new.count - suffix {
            low = min(low, new[prefix].range.location)
            high = max(high, NSMaxRange(new[new.count - suffix - 1].range))
        }
        high = min(high, length)
        guard high > low else { return nil }
        let tokens = new[prefix..<(new.count - suffix)].compactMap { token -> LoomCodeToken? in
            guard token.range.location >= low, NSMaxRange(token.range) <= high else { return nil }
            return LoomCodeToken(kind: token.kind, range: NSRange(location: token.range.location - low, length: token.range.length))
        }
        return (NSRange(location: low, length: high - low), tokens)
    }
}
