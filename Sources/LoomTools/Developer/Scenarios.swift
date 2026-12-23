import Foundation
import LoomCompiler
import LoomCore

extension LoomScenarioFile {
    public static func loadIfPresent(beside screen: URL) throws -> Self? {
        let stem = screen.deletingPathExtension()
        guard ["mock.json", "mock.loom"].contains(where: { FileManager.default.fileExists(atPath: stem.appendingPathExtension($0).path) }) else { return nil }
        return try load(beside: screen)
    }

    public static func load(beside screen: URL) throws -> Self {
        try load(beside: screen, readJSON: LoomToolJSON.read)
    }
}
