import Foundation

struct LoomCodeGutter {
    enum Tone: Equatable {
        case error, warning, caret, plain
    }

    var width: CGFloat = 50

    var caretLine: Int
    var errorLine: Int?
    var diagnostics: [Int: Bool] = [:]
    var changed: Set<Int> = []

    static func diagnosticLines(_ marks: [CodeDiagnosticMark]) -> [Int: Bool] {
        Dictionary(marks.map { ($0.line, $0.isError) }) { $0 || $1 }
    }

    static func answers(_ line: Int, _ diagnostics: [Int: Bool], errorLine: Int?) -> Bool { diagnostics[line] != nil || line == errorLine }

    static func next(after index: Int, in text: NSString, through end: Int) -> Int? {
        guard index < text.length else { return nil }
        let next = NSMaxRange(text.lineRange(for: NSRange(location: index, length: 0)))
        return next > end || (next >= text.length && text.character(at: text.length - 1) != 10) ? nil : next
    }

    func isError(_ line: Int) -> Bool? { diagnostics[line] ?? (line == errorLine ? true : nil) }

    func tone(_ line: Int) -> Tone { isError(line).map { $0 ? .error : .warning } ?? (line == caretLine ? .caret : .plain) }

    func band(_ row: CGRect) -> CGRect { CGRect(x: 0, y: row.minY, width: width - 1, height: row.height) }

    func caret(_ row: CGRect) -> CGRect { CGRect(x: 0, y: row.minY + 1, width: 2.5, height: max(4, row.height - 2)) }

    func change(_ line: Int, _ row: CGRect) -> CGRect? {
        changed.contains(line) ? CGRect(x: width - 5, y: row.minY, width: 3, height: row.height) : nil
    }

    func dot(_ row: CGRect) -> CGRect { CGRect(x: 6, y: row.midY - 3.5, width: 7, height: 7) }

    func number(_ size: CGSize, _ row: CGRect) -> CGPoint { CGPoint(x: width - size.width - 9, y: row.midY - size.height / 2) }
}
