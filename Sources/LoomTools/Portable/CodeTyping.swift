import Foundation
import LoomCompiler

enum LoomCodeTyping {
    enum Language {
        case loom, json, plain
    }

    enum Context {
        case code, quoted, literal
    }

    enum Key: Equatable {
        case skip
        case pair(String)
        case outdent(NSRange, String)
        case plain
    }

    static let indent = "    "
    private static let pairs: [Character: Character] = ["(": ")", "[": "]", "{": "}"]
    private static let closers: Set<Character> = [")", "]", "}"]

    private static func character(_ text: NSString, _ index: Int) -> Character? {
        guard index >= 0, index < text.length, let scalar = Unicode.Scalar(text.character(at: index)) else { return nil }
        return Character(scalar)
    }

    static func canComplete(_ source: String, at cursor: Int) -> Bool {
        let text = source as NSString
        guard cursor > 0, cursor <= text.length, let scalar = Unicode.Scalar(text.character(at: cursor - 1)) else { return false }
        return scalar == "." || scalar == "$" || scalar == "\"" || LoomCompletion.isIdentScalar(scalar)
    }

    static func context(in source: String, at offset: Int, language: Language) -> Context {
        if language == .plain { return LoomCompletion.isInString(source, at: offset) ? .quoted : .code }
        let json = language == .json
        let text = source as NSString
        guard offset > 0, offset <= text.length else { return .code }
        let bytes = Array(text.substring(to: offset).utf8)
        var quoted = false
        var interpolations = [Int]()
        var i = 0
        while i < bytes.count {
            let byte = bytes[i]
            i += 1
            if quoted {
                if byte == 92 {
                    guard i < bytes.count else { return .literal }
                    if !json && bytes[i] == 40 {
                        interpolations.append(1)
                        quoted = false
                    }
                    i += 1
                } else if byte == 34 || (json && (byte == 10 || byte == 13)) {
                    quoted = false
                }
                continue
            }
            switch byte {
            case 34:
                if !json && i + 1 < bytes.count && bytes[i] == 34 && bytes[i + 1] == 34 {
                    i += 2
                    while i + 2 < bytes.count && !(bytes[i] == 34 && bytes[i + 1] == 34 && bytes[i + 2] == 34) { i += 1 }
                    guard i + 2 < bytes.count else {
                        let preceding = bytes[i...].reversed().prefix { $0 == 34 }.count
                        let start = offset - preceding
                        if start + 3 <= text.length && text.substring(with: NSRange(location: start, length: 3)) == "\"\"\"" {
                            return .quoted
                        }
                        return .literal
                    }
                    i += 3
                } else {
                    quoted = true
                }
            case 47 where !json && i < bytes.count:
                if bytes[i] == 47 {
                    while i < bytes.count && bytes[i] != 10 { i += 1 }
                    guard i < bytes.count else { return .literal }
                    i += 1
                } else if bytes[i] == 42 {
                    i += 1
                    while i + 1 < bytes.count && !(bytes[i] == 42 && bytes[i + 1] == 47) { i += 1 }
                    guard i + 1 < bytes.count else { return .literal }
                    i += 2
                }
            case 40 where !interpolations.isEmpty:
                interpolations[interpolations.count - 1] += 1
            case 41 where !interpolations.isEmpty:
                interpolations[interpolations.count - 1] -= 1
                if interpolations.last == 0 {
                    interpolations.removeLast()
                    quoted = true
                }
            default: break
            }
        }
        return quoted ? .quoted : .code
    }

    static func typed(_ key: Character, in source: String, caret: Int, language: Language) -> Key {
        let text = source as NSString, next = character(text, caret), closes = closers.contains(key), quote = key == "\""
        let freeAfter = next.map { $0.isWhitespace || closers.contains($0) || $0 == "," || $0 == "." } ?? true
        let needsContext = (closes && language != .plain && (next == key || character(text, caret - 1) == " "))
            || (quote && (next == key || freeAfter)) || (pairs[key] != nil && freeAfter)
        let context = needsContext ? self.context(in: source, at: caret, language: language) : .code
        if next == key, (closes && context == .code) || (quote && context == .quoted) { return .skip }
        guard context == .code else { return .plain }
        if freeAfter, let closer = pairs[key] { return .pair(String([key, closer])) }
        if freeAfter, quote { return .pair("\"\"") }
        guard closes else { return .plain }
        let line = text.lineRange(for: NSRange(location: caret, length: 0)).location
        let head = text.substring(with: NSRange(location: line, length: caret - line))
        guard !head.isEmpty, head.allSatisfy({ $0 == " " }) else { return .plain }
        return .outdent(NSRange(location: line, length: head.count), String(repeating: " ", count: max(0, head.count - indent.count)) + String(key))
    }

    static func deletesPair(in source: String, caret: Int, language: Language) -> Bool {
        let text = source as NSString
        guard let before = character(text, caret - 1), let after = character(text, caret) else { return false }
        guard pairs[before] == after || (before == "\"" && after == "\"") else { return false }
        guard language != .loom || before != "\"" || character(text, caret + 1) != "\"" else { return false }
        return language == .plain || context(in: source, at: caret - 1, language: language) == .code
    }

    static func newline(in source: String, caret: Int, language: Language) -> (text: String, caret: Int?) {
        let text = source as NSString, line = text.lineRange(for: NSRange(location: caret, length: 0)), end = NSMaxRange(line)
        let boundary = end > 0 && text.character(at: end - 1) == 10 ? end : line.location
        let newline = boundary >= 2 && text.character(at: boundary - 2) == 13 && text.character(at: boundary - 1) == 10 ? "\r\n" : "\n"
        let head = text.substring(with: NSRange(location: line.location, length: caret - line.location))
        let start = newline + String(head.prefix { $0 == " " || $0 == "\t" })
        let opens = head.trimmingCharacters(in: .whitespaces).last.map { pairs[$0] != nil } == true
            && (language == .plain || context(in: source, at: caret, language: language) == .code)
        guard opens else { return (start, nil) }
        guard let next = character(text, caret), closers.contains(next) else { return (start + indent, nil) }
        return (start + indent + start, (start + indent).utf16.count)
    }

    static func libraryImport(_ library: String, in source: String) -> (location: Int, text: String) {
        let text = source as NSString
        var position = 0, location = 0, separator = "\n", needsSeparator = false
        while position < text.length {
            var end = 0, contentsEnd = 0
            text.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: position, length: 0))
            let line = text.substring(with: NSRange(location: position, length: contentsEnd - position)).trimmingCharacters(in: .whitespaces)
            if end > contentsEnd { separator = text.substring(with: NSRange(location: contentsEnd, length: end - contentsEnd)) }
            if line.hasPrefix("import ") {
                location = end
                needsSeparator = contentsEnd == end
            } else if !line.isEmpty, !line.hasPrefix("//") {
                break
            }
            position = end
        }
        return (location, (needsSeparator ? separator : "") + "import " + library + separator)
    }

    static func caret(inside snippet: String) -> Int? {
        let text = snippet as NSString, parenthesis = text.range(of: "(").location, quotes = text.range(of: "\"\"").location
        if quotes != NSNotFound, parenthesis == NSNotFound || quotes < parenthesis + 2 { return quotes + 1 }
        if parenthesis != NSNotFound, snippet.hasSuffix(")") {
            let argument = text.range(of: ": ", range: NSRange(location: parenthesis, length: text.length - parenthesis)).location
            return argument == NSNotFound ? parenthesis + 1 : argument + 2
        }
        let braces = text.range(of: "{  }").location
        return braces == NSNotFound ? nil : braces + 2
    }

    static func toggledComment(_ text: String) -> String {
        var lines: [(text: Substring, ending: Substring)] = [], start = text.startIndex
        for index in text.indices where text[index].isNewline {
            let next = text.index(after: index)
            lines.append((text[start ..< index], text[index ..< next]))
            start = next
        }
        if start < text.endIndex { lines.append((text[start...], "")) }
        func isBlank(_ line: Substring) -> Bool { line.trimmingCharacters(in: .whitespaces).isEmpty }
        let filled = lines.map(\.text).filter { !isBlank($0) }
        let commented = !filled.isEmpty && filled.allSatisfy { $0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        let indent = filled.map { $0.prefix { $0 == " " }.count }.min() ?? 0
        var toggled = ""
        for (line, ending) in lines {
            if isBlank(line) {
                toggled += line
            } else if commented, let marker = line.range(of: "//") {
                let tail = line[marker.upperBound...]
                toggled += line[..<marker.lowerBound]
                toggled += tail.first == " " ? tail.dropFirst() : tail
            } else {
                let index = line.index(line.startIndex, offsetBy: indent)
                toggled += line[..<index]
                toggled += "// "
                toggled += line[index...]
            }
            toggled += ending
        }
        return toggled
    }
}
