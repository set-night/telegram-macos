import LoomCore

struct MeshFilter3D: Equatable {
    var hide: [String] = []
    var show: [String] = []

    static let maxPatterns = 64

    init?(_ value: Value?) {
        guard case let .record(r)? = value else { return nil }
        func patterns(_ v: Value?) -> [String] {
            (v?.asList ?? (v.flatMap { $0.asString }.map { [Value.string($0)] } ?? [])).compactMap { $0.asString?.lowercased() }.filter { !$0.isEmpty }.prefix(Self.maxPatterns).map { String($0.prefix(200)) }
        }
        hide = patterns(r["hide"])
        show = patterns(r["show"])
        if hide.isEmpty && show.isEmpty { return nil }
    }

    static func matches(_ pattern: String, _ name: String) -> Bool {
        if pattern == "*" { return true }
        if pattern.hasSuffix(".*") { return name.hasPrefix(String(pattern.dropLast())) || name == String(pattern.dropLast(2)) }
        return name == pattern
    }

    func hides(_ name: String) -> Bool {
        let key = name.lowercased()
        guard hide.contains(where: { Self.matches($0, key) }) else { return false }
        return !show.contains(where: { Self.matches($0, key) })
    }
}
