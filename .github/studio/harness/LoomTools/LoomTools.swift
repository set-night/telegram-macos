import Foundation

public final class LoomEditorObservation {}
public enum LoomEditorChange { case source }
public struct LoomEditorProblem {
    public let isError: Bool
    public let line: Int
    public let column: Int
    public let message: String
}
public final class LoomEditorView {
    public init() {}
    public var source = ""
    public var isCodeEditable = true
    public var compileDiagnostics: [LoomEditorProblem] = []
    public func observe(_ body: @escaping (LoomEditorView, LoomEditorChange) -> Void) -> LoomEditorObservation { LoomEditorObservation() }
    public func setSource(_ text: String) { source = text }
    public func replaceSource(in range: NSRange, with text: String) { source = (source as NSString).replacingCharacters(in: range, with: text) }
    public func markAssistantEdit(inserted: NSRange?, removed: NSRange?, caret: Int?) {}
    public func clearAssistantMarks() {}
    public func compileNow() {}
}
