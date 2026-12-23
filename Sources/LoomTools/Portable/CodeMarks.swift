import Foundation

struct CodeDiagnosticMark: Equatable {
    let line: Int
    let column: Int
    let range: NSRange
    let message: String
    let isError: Bool
    let hasQuickFix: Bool

    func shown(in length: Int) -> NSRange? {
        guard range.location >= 0, range.location < length else { return nil }
        return NSRange(location: range.location, length: max(1, min(range.length, length - range.location)))
    }

    static func byLine(_ marks: [CodeDiagnosticMark]) -> [Int: CodeDiagnosticMark] {
        Dictionary(marks.lazy.filter { $0.line > 0 }.map { ($0.line, $0) }) { !$0.isError && $1.isError ? $1 : $0 }
    }
}

struct LoomCodeWave {
    static let step: CGFloat = 3, height: CGFloat = 1.5
    let frame: CGRect
    let points: [CGPoint]

    init(under box: CGRect) {
        frame = CGRect(x: box.minX, y: box.maxY - 3, width: max(10, box.width), height: 4)
        let base = box.maxY - 1.5
        var points = [CGPoint(x: box.minX, y: base)], x = box.minX
        while x < box.maxX {
            x = min(box.maxX, x + Self.step)
            points.append(CGPoint(x: x, y: base + (points.count % 2 == 1 ? -Self.height : Self.height)))
        }
        self.points = points
    }
}

struct LoomCodeLineMarks {
    private var x: CGFloat
    private let middle: CGFloat
    private let width: CGFloat

    init(after line: CGRect, width: CGFloat) {
        x = line.maxX + 12
        middle = line.midY
        self.width = width
    }

    static func anchor(of line: NSRange, in text: NSString) -> Int {
        let end = line.location + text.substring(with: line).trimmingCharacters(in: .newlines).utf16.count
        return max(line.location, min(end > 0 ? end - 1 : line.location, text.length - 1))
    }

    mutating func swatch() -> CGRect? {
        guard x + 14 < width - 12 else { return nil }
        defer { x += 15 }
        return CGRect(x: x, y: middle - 5.5, width: 11, height: 11)
    }

    var hasRoomForPicture: Bool { x + 18 < width - 12 }

    mutating func picture() -> CGRect {
        defer { x += 21 }
        return CGRect(x: x, y: middle - 7.5, width: 17, height: 15)
    }

    var hasRoomForMessage: Bool { x + 48 < width - 8 }

    func message(_ text: CGFloat) -> CGRect {
        CGRect(x: x, y: middle - 8, width: min(width - x - 10, text + 14), height: 16)
    }
}

struct LoomCodePicture: Equatable {
    let name: String

    init(_ raw: String) { name = raw.hasPrefix("sf:") ? String(raw.dropFirst(3)) : raw }

    var isSymbol: Bool {
        !name.isEmpty && name.utf8.allSatisfy { ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 46 }
    }
}
