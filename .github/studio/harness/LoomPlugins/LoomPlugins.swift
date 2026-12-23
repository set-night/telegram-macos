import Foundation

public struct LoomPluginMetadataPending: Error { public let inputs: [String] }
public enum LoomPluginMetadata {
    public static func prepare(_ inputs: [String], _ done: @escaping (Error?) -> Void) { done(nil) }
}
public struct LoomPluginError: LocalizedError { public var errorDescription: String? { nil } }
public enum LoomPluginArchive { public typealias Sign = (Data) throws -> Data }
public enum LoomPluginPackage { public typealias VerifySignature = (Data) -> Bool }
public struct LoomPluginExport {
    public let archive: Data
    public let digest: String
    public let files: [String: Data]
    public let signer: String?
}
