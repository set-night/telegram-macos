import TelegramRust

public final class VideoMessageMachine {
    public enum Phase: UInt8, Equatable { case idle, starting, recording, pausing, paused, stopping, finished, stopped, failed }

    public struct Take: Equatable {
        public let path: String
        public let seconds: Double

        public init(path: String, seconds: Double) { (self.path, self.seconds) = (path, seconds) }
    }

    public enum Event: Equatable {
        case start, restore([Take]), ready, prepared
        case elapsed(Double)
        case ended(seconds: Double), joined(Int, Take?)
        case pause, resume(path: String), trim(Range<Double>, path: String), stop, cancel
        case deviceLost, failure
    }

    public enum Effect: Equatable {
        case openCapture, closeCapture
        case begin(String), end
        case join(Int, [String], range: Range<Double>?, path: String), abandonJoin
        case publish(Phase)
        case notStored(seconds: Double?, isSent: Bool)
        case remove([String])
    }

    public static let limit = 60.0, shortest = 0.5

    private struct Snapshot {
        let phase: Phase
        let isEnding: Bool
        let isTrimming: Bool
        let isOriginalTake: Bool
        let completed: Double
        let total: Double
        let result: Take?
        let files: [String]
        let segments: [Take]
    }

    private let id: UInt64

    public init(path: String) {
        let input = Array(path.utf8)
        id = telegram_video_message_open(0, input, input.count).object ?? 0
    }

    deinit {
        if id != 0 { _ = loom_bridge_free(id) }
    }

    public var phase: Phase { snapshot().phase }
    public var result: Take? { snapshot().result }
    public var files: [String] { snapshot().files }
    public var segments: [Take] { snapshot().segments }
    public var completed: Double { snapshot().completed }
    public var total: Double { snapshot().total }
    public var isOriginalTake: Bool { snapshot().isOriginalTake }
    public var isEnding: Bool { snapshot().isEnding }
    public var isTrimming: Bool { snapshot().isTrimming }

    public func handle(_ event: Event) -> [Effect] {
        let input = encode(event)
        guard id != 0, let bytes = telegram_video_message_step(id, input, input.count).bytes else { return [] }
        var reader = TelegramRustReader(bytes)
        guard let count = reader.u32() else { return [] }
        return (0 ..< Int(count)).compactMap { _ in decodeEffect(&reader) }
    }

    private func snapshot() -> Snapshot {
        guard id != 0, let bytes = telegram_video_message_query(id, [], 0).bytes else {
            return Snapshot(phase: .failed, isEnding: false, isTrimming: false, isOriginalTake: false, completed: 0, total: 0, result: nil, files: [], segments: [])
        }
        var reader = TelegramRustReader(bytes)
        let phase = reader.u8().flatMap(Phase.init(rawValue:)) ?? .failed
        let flags = reader.u8() ?? 0
        let completed = reader.f64() ?? 0
        let total = reader.f64() ?? 0
        let result = (reader.u8() == 1) ? decodeTake(&reader) : nil
        let files = decodeStrings(&reader)
        let segments = decodeTakes(&reader)
        return Snapshot(phase: phase, isEnding: flags & 1 != 0, isTrimming: flags & 2 != 0, isOriginalTake: flags & 4 != 0,
                        completed: completed, total: total, result: result, files: files, segments: segments)
    }

    private func decodeEffect(_ reader: inout TelegramRustReader) -> Effect? {
        switch reader.u8() {
        case 0: return .openCapture
        case 1: return .closeCapture
        case 2: return reader.string().map(Effect.begin)
        case 3: return .end
        case 4:
            guard let id = reader.i64(), let count = reader.u32() else { return nil }
            let paths = (0 ..< Int(count)).compactMap { _ in reader.string() }
            guard paths.count == Int(count), let hasRange = reader.u8() else { return nil }
            let range = hasRange == 1 ? reader.f64().flatMap { start in reader.f64().map { start ..< $0 } } : nil
            guard hasRange == 0 || range != nil, let path = reader.string() else { return nil }
            return .join(Int(id), paths, range: range, path: path)
        case 5: return .abandonJoin
        case 6: return reader.u8().flatMap(Phase.init(rawValue:)).map(Effect.publish)
        case 7:
            guard let hasSeconds = reader.u8(), let sent = reader.u8() else { return nil }
            let seconds = hasSeconds == 1 ? reader.f64() : nil
            guard hasSeconds == 0 || seconds != nil else { return nil }
            return .notStored(seconds: seconds, isSent: sent != 0)
        case 8:
            guard let count = reader.u32() else { return nil }
            let paths = (0 ..< Int(count)).compactMap { _ in reader.string() }
            return paths.count == Int(count) ? .remove(paths) : nil
        default: return nil
        }
    }

    private func decodeTake(_ reader: inout TelegramRustReader) -> Take? {
        guard let path = reader.string(), let seconds = reader.f64() else { return nil }
        return Take(path: path, seconds: seconds)
    }

    private func decodeTakes(_ reader: inout TelegramRustReader) -> [Take] {
        guard let count = reader.u32() else { return [] }
        return (0 ..< Int(count)).compactMap { _ in decodeTake(&reader) }
    }

    private func decodeStrings(_ reader: inout TelegramRustReader) -> [String] {
        guard let count = reader.u32() else { return [] }
        return (0 ..< Int(count)).compactMap { _ in reader.string() }
    }

    private func encode(_ event: Event) -> [UInt8] {
        var output: [UInt8] = []
        func take(_ value: Take) {
            output.append(count: value.path.utf8)
            output.append(littleEndian: value.seconds.bitPattern)
        }
        switch event {
        case .start: output.append(0)
        case let .restore(takes):
            output.append(1)
            output.append(littleEndian: UInt32(takes.count))
            takes.forEach(take)
        case .ready: output.append(2)
        case .prepared: output.append(3)
        case let .elapsed(seconds): output.append(4); output.append(littleEndian: seconds.bitPattern)
        case let .ended(seconds): output.append(5); output.append(littleEndian: seconds.bitPattern)
        case let .joined(id, value):
            output.append(6)
            output.append(littleEndian: Int64(id))
            output.append(value == nil ? 0 : 1)
            if let value { take(value) }
        case .pause: output.append(7)
        case let .resume(path): output.append(8); output.append(count: path.utf8)
        case let .trim(range, path):
            output.append(9)
            output.append(littleEndian: range.lowerBound.bitPattern)
            output.append(littleEndian: range.upperBound.bitPattern)
            output.append(count: path.utf8)
        case .stop: output.append(10)
        case .cancel: output.append(11)
        case .deviceLost: output.append(12)
        case .failure: output.append(13)
        }
        return output
    }
}
