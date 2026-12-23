import Foundation
import LoomCore

protocol TextLines {
    var lines: Int { get }
    var truncated: Bool { get }
    var widths: [Double] { get }
    var baselines: [Double] { get }
    var height: Double { get }
    var ascent: Double { get }
    var descent: Double { get }
    func start(_ line: Int) -> Int
    func end(_ line: Int) -> Int
    func x(_ line: Int, _ byte: Int) -> Double
}

extension TextBlock: TextLines {}

struct LaidText {
    let block: TextLines
    let spans: [Span]

    var text: String { spans.map(\.text).joined() }

    func face(at byte: Int) -> Face {
        var end = 0
        for span in spans {
            end += span.text.utf8.count
            if byte < end { return span.face }
        }
        return spans[spans.count - 1].face
    }
}

struct TextQueries {
    private struct Piece {
        let line: Int
        let bytes: Range<Int>
        let units: Range<Int>
        let text: String
    }

    private static let limit = 16_384
    private static let inkLimit = 1024
    private static let clusterLimit = 4096
    private static let padding = 5.0

    let lay: (Value, Style, CGFloat, Int?) -> LaidText?
    let ellipsis: (Face) -> Double

    init(lay: @escaping (Value, Style, CGFloat, Int?) -> LaidText?, ellipsis: @escaping (Face) -> Double) {
        self.lay = lay
        self.ellipsis = ellipsis
    }

    init(_ type: Typesetter) {
        self.init(lay: { type.laid($0, style: $1, maxWidth: $2, lineLimit: $3).map { LaidText(block: $0.block, spans: $0.spans) } }, ellipsis: { type.line("…", $0, Ink(0, 0, 0)).widths.first ?? 0 })
    }

    static let install: Void = {
        typealias Query = (TextQueries, [Value]) -> Value
        let queries: [String: Query] = [
            "text.measure": { $0.again("text.measure", $1) }, "text.size": { $0.again("text.size", $1) }, "text.drawingSize": { $0.again("text.drawingSize", $1) },
            "text.clusters": { $0.clusters($1) }, "text.lines": { $0.lines($1) }, "text.frames": { $0.frames($1) },
            "text.font": { $0.font($1) }, "text.ink": { $0.ink($1) }, "text.containerSize": { $0.containerSize($1) },
        ]
        for (name, query) in queries {
            let known = LoomStandardLibrary.environmentQueries[name]
            LoomStandardLibrary.environmentQueries[name] = { args, environment in
                guard let type = (environment as? Environment)?.type else { return known?(args, environment) ?? .null }
                return query(TextQueries(type), args)
            }
        }
    }()

    private static func argument(_ args: [Value], _ i: Int) -> Value { args.indices.contains(i) ? args[i] : .null }

    static func plain(_ font: Value) -> Value {
        guard case let .record(record) = font else { return font == .null ? .int(13) : font }
        guard let name = record["name"]?.asString else { return font }
        var fields = font.fields ?? [:]
        fields["name"] = nil
        if ["mono", "menlo", "courier"].contains(where: name.lowercased().contains) { fields["monospaced"] = .bool(true) }
        return .record(fields)
    }

    static func flat(_ source: Value) -> Value {
        guard case let .list(items) = source else { return source }
        return .list(items.map { item in
            guard var fields = item.fields else { return item }
            let font = fields.removeValue(forKey: "font")
            if let size = font?.asDouble { fields["size"] = .double(size) } else { fields.merge(font?.fields ?? [:]) { $1 } }
            guard var result = plain(.record(fields)).fields else { return item }
            if let mono = result.removeValue(forKey: "monospaced"), result["mono"] == nil { result["mono"] = mono }
            return .record(result)
        })
    }

    private func again(_ name: String, _ args: [Value]) -> Value {
        let font = Self.argument(args, 1), known = Self.plain(font)
        guard known != font, let laid = laid(args, width: Self.argument(args, 2), lineLimit: Self.argument(args, 3)) else { return .null }
        let width = laid.block.widths.max() ?? 0, height = Double(laid.block.lines) * laid.block.height
        if name == "text.drawingSize" { return .list([.double(width), .double(height)]) }
        return .list([.double(name == "text.measure" ? width.rounded(.up) : width), .double(height), .int(laid.block.lines)])
    }

    private func laid(_ args: [Value], width: Value, lineLimit: Value = .null) -> LaidText? {
        guard let style = LoomTextMeasure.rendererStyle(Self.plain(Self.argument(args, 1))) else { return nil }
        return lay(Self.flat(Self.argument(args, 0)), style, LoomTextMeasure.width(width), LoomTextMeasure.lineLimit(lineLimit))
    }

    private func pieces(_ laid: LaidText) -> [Piece] {
        let block = laid.block, bytes = Array(laid.text.utf8)
        var found: [Piece] = [], unit = 0
        for line in 0..<block.lines {
            let from = min(block.start(line), bytes.count), next = line + 1 < block.lines ? block.start(line + 1) : block.truncated ? block.end(line) : bytes.count
            let end = max(from, min(next, bytes.count)), text = String(decoding: bytes[from..<end], as: UTF8.self), units = text.utf16.count
            found.append(Piece(line: line, bytes: from..<end, units: unit..<unit + units, text: text))
            unit += units
        }
        return found
    }

    private func rightToLeft(_ block: TextLines, _ line: Int) -> Bool { block.start(line) < block.end(line) && block.x(line, block.start(line)) > 0.5 }

    func clusters(_ args: [Value]) -> Value {
        guard let laid = laid(args, width: Self.argument(args, 2), lineLimit: Self.argument(args, 3)) else { return .list([]) }
        let block = laid.block
        var list: [Value] = []
        for piece in pieces(laid) {
            let last = piece.line == block.lines - 1 && block.truncated, turned = rightToLeft(block, piece.line), face = laid.face(at: piece.bytes.upperBound)
            let mark = last ? ellipsis(face) : 0
            let end = turned ? 0 : block.widths[piece.line] - mark
            func edge(_ byte: Int) -> Double { byte >= block.end(piece.line) ? end : block.x(piece.line, byte) }
            var found: [(x: Double, fields: [String: Value])] = []
            func add(_ text: String, _ index: Int, _ caret: Double, _ caretEnd: Double, _ face: Face, token: Bool = false) {
                found.append((min(caret, caretEnd), [
                    "text": .string(text), "index": .int(index), "length": .int(token ? 0 : text.utf16.count), "line": .int(piece.line),
                    "x": .double(min(caret, caretEnd)), "caret": .double(caret), "caretEnd": .double(caretEnd), "width": .double(abs(caretEnd - caret)),
                    "top": .double(Double(piece.line) * block.height), "baseline": .double(block.baselines[piece.line]), "truncation": .bool(token),
                    "font": .string(face.family), "size": .double(face.size), "glyphs": .int(1), "lineAscent": .double(block.ascent), "lineDescent": .double(block.descent),
                ]))
            }
            var byte = piece.bytes.lowerBound, unit = piece.units.lowerBound
            for character in piece.text {
                let text = String(character), next = byte + text.utf8.count
                add(text, unit, edge(byte), edge(next), laid.face(at: byte))
                (byte, unit) = (next, unit + text.utf16.count)
            }
            if last { add("…", -1, end, end + mark, face, token: true) }
            for (i, cluster) in found.enumerated().sorted(by: { ($0.element.x, $0.offset) < ($1.element.x, $1.offset) }).map(\.element).enumerated() {
                list.append(.record(cluster.fields.merging(["glyphIndex": .int(i)]) { $1 }))
            }
        }
        return list.count <= Self.clusterLimit ? .list(list) : .null
    }

    func lines(_ args: [Value]) -> Value {
        guard let laid = laid(args, width: Self.argument(args, 2)) else { return .list([]) }
        guard laid.text.utf16.count <= Self.limit else { return .null }
        return .list(pieces(laid).map { piece in
            .record([
                "text": .string(piece.text), "index": .int(piece.units.lowerBound), "length": .int(piece.units.count), "width": .double(laid.block.widths[piece.line]),
                "baseline": .double(laid.block.baselines[0]), "ink": Self.value(ink(piece, laid)),
            ])
        })
    }

    func frames(_ args: [Value]) -> Value {
        guard let laid = laid(args, width: Self.argument(args, 2), lineLimit: Self.argument(args, 3)) else { return .list([]) }
        guard laid.text.utf16.count <= Self.limit else { return .null }
        let block = laid.block, height = (block.ascent + block.descent).rounded(.down)
        return .list((0..<block.lines).map { line in
            .record(["y": .double(block.baselines[line]), "width": .double(block.widths[line].rounded(.up)), "height": .double(height), "rtl": .bool(rightToLeft(block, line))])
        })
    }

    func font(_ args: [Value]) -> Value {
        guard let laid = laid([.string("x"), Self.argument(args, 0)], width: .null) else { return .null }
        let size = laid.face(at: 0).size
        return .record(["ascender": .double(laid.block.ascent), "descender": .double(-laid.block.descent), "leading": .double(0),
                        "capHeight": .double(size * GlyphShape.capHeight), "xHeight": .double(size * GlyphShape.xHeight)])
    }

    func ink(_ args: [Value]) -> Value {
        guard case let .string(text) = Self.argument(args, 0), !text.isEmpty, text.utf16.count <= Self.inkLimit,
              let laid = laid(args, width: .null), let piece = pieces(laid).first, let rect = ink(piece, laid) else { return .null }
        let scale = Self.argument(args, 2)
        guard scale != .null else { return Self.value(rect) }
        guard let scale = scale.asDouble, scale > 0, scale <= 16 else { return .null }
        let middle = laid.block.widths[0] / 2
        let left = ((Double(rect.minX) - middle) * scale).rounded(.down) - 2, right = ((Double(rect.maxX) - middle) * scale).rounded(.up) + 2
        let top = (Double(rect.minY) * scale).rounded(.down) - 2, bottom = (Double(rect.maxY) * scale).rounded(.up) + 2
        return Self.value(CGRect(x: left / scale, y: top / scale, width: (right - left) / scale, height: (bottom - top) / scale))
    }

    func containerSize(_ args: [Value]) -> Value {
        guard case let .string(text) = Self.argument(args, 0), text.utf16.count <= Self.limit else { return .null }
        let width = LoomTextMeasure.width(Self.argument(args, 2)), room = width < .greatestFiniteMagnitude ? Value.double(max(1, Double(width) - Self.padding * 2)) : .null
        guard let laid = laid([.string(text.isEmpty ? "x" : text), Self.argument(args, 1)], width: room) else { return .null }
        let widest = text.isEmpty ? 0 : laid.block.widths.max() ?? 0
        return .list([.double(widest + Self.padding * 2), .double(Double(laid.block.lines) * (laid.block.ascent + laid.block.descent).rounded(.up))])
    }

    private static func value(_ rect: CGRect?) -> Value {
        rect.map { .list([.double(Double($0.minX)), .double(Double($0.minY)), .double(Double($0.width)), .double(Double($0.height))]) } ?? .null
    }

    private func ink(_ piece: Piece, _ laid: LaidText) -> CGRect? {
        let block = laid.block, end = rightToLeft(block, piece.line) ? 0 : block.widths[piece.line]
        var byte = piece.bytes.lowerBound, rect = CGRect.null
        for character in piece.text {
            let next = byte + String(character).utf8.count, size = laid.face(at: byte).size
            defer { byte = next }
            guard let shape = GlyphShape(character) else { continue }
            func edge(_ byte: Int) -> Double { byte >= block.end(piece.line) ? end : block.x(piece.line, byte) }
            let a = edge(byte), b = edge(next), side = min(size * shape.side, abs(b - a) / 4)
            guard abs(b - a) > 0 else { continue }
            rect = rect.union(CGRect(x: min(a, b) + side, y: -size * shape.top, width: abs(b - a) - side * 2, height: size * (shape.top - shape.bottom)))
        }
        return rect.isNull ? nil : rect
    }
}

struct GlyphShape {
    static let capHeight = 0.7, xHeight = 0.52
    let top: Double
    let bottom: Double
    let side: Double

    init?(_ character: Character) {
        guard !character.isWhitespace, let first = character.unicodeScalars.first, !first.properties.isDefaultIgnorableCodePoint else { return nil }
        let picture = first.properties.isEmojiPresentation || character.unicodeScalars.contains { $0.value == 0xfe0f }
        let low = "gjpqyQ,;()[]{}|/\\@$".contains(character) ? -0.18 : 0.0
        switch character {
        case _ where picture: (top, bottom, side) = (0.92, -0.2, 0)
        case ".", ",", "…", "_": (top, bottom, side) = (0.12, low, 0.07)
        case "-", "\u{2212}", "–", "—", "~", "·": (top, bottom, side) = (0.4, 0.28, 0.06)
        case "+", "=", "×", "<", ">", "≈": (top, bottom, side) = (0.58, 0.08, 0.06)
        case "'", "\"", "*", "°", "’", "“", "”": (top, bottom, side) = (0.74, 0.44, 0.06)
        case "a", "c", "e", "g", "m", "n", "o", "p", "q", "r", "s", "u", "v", "w", "x", "y", "z", ":", ";": (top, bottom, side) = (Self.xHeight, low, 0.06)
        default: (top, bottom, side) = (Self.capHeight, low, 0.06)
        }
    }
}
