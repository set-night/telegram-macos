import Foundation
import LoomPlugins

public struct StudioError: LocalizedError, CustomStringConvertible {
    public let description: String
    public let kind: String
    public var errorDescription: String? { description }
    public init(_ description: String, kind: String = "invalid") { (self.description, self.kind) = (description, kind) }
    static func budget(_ text: String) -> StudioError { StudioError(text, kind: "budget") }
    static func denied(_ text: String) -> StudioError { StudioError(text, kind: "denied") }
    static func unavailable(_ text: String) -> StudioError { StudioError(text, kind: "unavailable") }
}

enum StudioJSON {
    static func object(_ data: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
    static func data(_ object: Any) -> Data { (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data() }
}

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String? { (self[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
}

public enum StudioEvent {
    case toolStarted(name: String, params: [String: Any])
    case toolFinished(name: String, params: [String: Any], reply: [String: Any])
    case draftChanged(id: String, actor: String)
}

public final class StudioObservation {
    private let cancel: () -> Void
    init(_ cancel: @escaping () -> Void) { self.cancel = cancel }
    deinit { cancel() }
}

public struct StudioBuild {
    public let name: String, version: String, digest: String
    public let permissions: [String], places: [String], files: [String]
}

struct StudioToolSpec {
    let name: String, title: String, rule = "allow", required: [String] = []
    let parameters: [String: [String: Any]] = ["id": [:], "files": [:]]
}

enum StudioWorkbench {
    static let placeholderPath = "assistant:start", placeholder = ""
}

public protocol AssistantStudioPresenter: AnyObject {
    func confirm(title: String, text: String, action: String, completion: @escaping (Bool) -> Void)
}

public struct AssistantStudioEnvironment {
    public weak var presenter: AssistantStudioPresenter?
    public var allowsDraftInstallation = true
}

public final class AssistantStudio {
    struct StudioFailure: Error { let reply: [String: Any] }
    static let specs = ["addon_new", "addon_read", "addon_write", "addon_check", "addon_test", "addon_preview", "addon_apply"].map { StudioToolSpec(name: $0, title: $0) }
    public static var toolNames: Set<String> { Set(specs.map(\.name)) }

    public var environment = AssistantStudioEnvironment()
    public let isDraftAvailable = true
    private var files: [String: String]
    private var edits: [(seq: Int, before: [String: String])] = []
    private var observers: [UUID: (StudioEvent) -> Void] = [:]

    public init(files: [String: String]) { self.files = files }

    public func addObserver(_ handler: @escaping (StudioEvent) -> Void) -> StudioObservation {
        let key = UUID()
        observers[key] = handler
        return StudioObservation { [weak self] in self?.observers[key] = nil }
    }

    private func notify(_ event: StudioEvent) { Array(observers.values).forEach { $0(event) } }

    public func hasDraft(_ id: String) -> Bool { !files.isEmpty }
    public func draftFiles(_ id: String) throws -> [String: Data] { files.mapValues { Data($0.utf8) } }
    public func draftText(_ id: String, path: String) -> String? { files[path] }
    public func isTested(_ id: String) -> Bool { false }

    @discardableResult
    private func change(_ changes: [String: String?]) -> Int {
        edits.append((edits.count + 1, files))
        for (path, text) in changes { files[path] = text }
        return edits.count
    }

    public func writeByUser(_ id: String, files changes: [String: String?], summary: String = "") throws {
        change(changes)
        notify(.draftChanged(id: id, actor: "user"))
    }

    public func importAsset(_ id: String, name: String, data: Data) throws -> String { "assets/" + name }

    public func undoEdit(_ id: String, seq: Int) throws -> [String: Data] {
        guard let edit = edits.first(where: { $0.seq == seq }) else { throw StudioError("no change \(seq)", kind: "missing") }
        let restored = edit.before
        change(Dictionary(uniqueKeysWithValues: Set(files.keys).union(restored.keys).map { ($0, restored[$0]) }))
        notify(.draftChanged(id: id, actor: "undo"))
        return restored.mapValues { Data($0.utf8) }
    }

    public func build(_ id: String) throws -> StudioBuild { throw StudioError("not here") }
    public func exportPackage(_ id: String, sign: LoomPluginArchive.Sign? = nil, verifier: LoomPluginPackage.VerifySignature? = nil) throws -> LoomPluginExport { throw StudioError("not here") }

    public func call(_ name: String, _ params: [String: Any], completion: @escaping ([String: Any]) -> Void) {
        notify(.toolStarted(name: name, params: params))
        var reply: [String: Any] = ["ok": true]
        if name == "addon_write", let written = params["files"] as? [String: Any] {
            reply["edit_seq"] = change(written.mapValues { $0 as? String })
        }
        notify(.toolFinished(name: name, params: params, reply: reply))
        completion(reply)
    }
}
