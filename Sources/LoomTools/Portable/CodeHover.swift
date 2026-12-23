import Foundation
import LoomCompiler

enum LoomCodeHover {
    static func diagnostic(at offset: Int, in marks: [CodeDiagnosticMark]) -> (range: NSRange, entry: LoomDocEntry)? {
        guard let mark = marks.first(where: { NSLocationInRange(offset, $0.range) }) else { return nil }
        let title = mark.isError ? "Compile Error" : "Compiler Warning"
        return (mark.range, LoomDocEntry(name: title, qualifiedName: title, category: "Diagnostics", kind: .keyword, signature: "Line \(mark.line), Column \(mark.column)",
                                         summary: mark.message, detail: mark.message, example: mark.hasQuickFix ? "A quick fix is available in the Diagnostics panel." : nil))
    }

    static func anchor(_ range: NSRange, in length: Int) -> NSRange {
        NSRange(location: max(0, min(range.location, length)), length: max(0, min(range.length, max(0, length - max(0, range.location)))))
    }

    static func shades(day: String?, night: String?, or color: String) -> String {
        let shades = [day.map { "Day " + $0 }, night.map { "Night " + $0 }].compactMap { $0 }
        return shades.isEmpty ? color : shades.joined(separator: "  ·  ")
    }

    static func literal(_ range: NSRange, in source: String) -> String? {
        let text = source as NSString
        return NSMaxRange(range) <= text.length ? text.substring(with: range).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) : nil
    }
}

struct LoomCodeListing {
    let range: NSRange
    let partial: String
    private let triggered: Bool

    init(_ range: NSRange, in source: String, caret: Int) {
        let text = source as NSString
        func unit(_ index: Int) -> Character? {
            guard index >= 0, index < text.length else { return nil }
            return Unicode.Scalar(text.character(at: index)).map(Character.init)
        }
        self.range = range
        partial = text.substring(with: range)
        switch unit(range.location - 1) {
        case ".": triggered = unit(range.location - 2)?.isNumber != true
        case "$": triggered = true
        case "\"": triggered = LoomCompletion.isInString(source, at: caret)
        default: triggered = false
        }
    }

    func opens(_ count: Int, first: String?, asked: Bool) -> Bool {
        count > 0 && !(count == 1 && first == partial) && (asked || !partial.isEmpty || triggered)
    }

    static func keeps(_ range: NSRange, caret: Int) -> Bool { caret >= range.location && caret <= NSMaxRange(range) + 1 }
}
