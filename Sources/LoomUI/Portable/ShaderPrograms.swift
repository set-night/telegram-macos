final class LoomShaderPrograms<Library, Function, Pipeline> {
    static var documentLimit: Int { 16 }

    private let hidden: Set<String>
    private let find: (Library, String) -> Function?
    private let build: (Function, Bool) -> Pipeline?
    private var shared: [Library] = []
    private var documents: [Int: Library] = [:]
    private var order: [Int] = []
    private var waiting: [Int: [() -> Void]] = [:]
    private var pipelines: [String: Pipeline] = [:]
    private var missing: Set<String> = []
    private(set) var failures: [Int: String] = [:]

    init(hidden: Set<String>, find: @escaping (Library, String) -> Function?, build: @escaping (Function, Bool) -> Pipeline?) {
        self.hidden = hidden
        self.find = find
        self.build = build
    }

    func add(_ library: Library) {
        shared.insert(library, at: 0)
        missing.removeAll()
    }

    func function(_ name: String, library key: Int? = nil) -> Function? {
        if let own = key.flatMap({ documents[$0] }).flatMap({ find($0, name) }) { return own }
        return shared.lazy.compactMap { self.find($0, name) }.first
    }

    func document(_ program: String, embedded: () -> Library?, compile: (@escaping (Library?, String?) -> Void) -> Void, ready: @escaping () -> Void) -> Int {
        var h = Hasher()
        h.combine(program)
        let key = h.finalize()
        if documents[key] != nil {
            order.removeAll { $0 == key }
            order.append(key)
            return key
        }
        if failures[key] != nil { return key }
        order.append(key)
        if waiting[key] != nil {
            waiting[key]?.append(ready)
            return key
        }
        if let library = embedded() {
            keep(library, for: key)
            return key
        }
        waiting[key] = [ready]
        compile { [weak self] library, message in
            guard let self else { return }
            if let library { self.keep(library, for: key) } else { self.failures[key] = message ?? "compile failed" }
            let waiting = self.waiting.removeValue(forKey: key) ?? []
            if library != nil { waiting.forEach { $0() } }
        }
        return key
    }

    private func keep(_ library: Library, for key: Int) {
        documents[key] = library
        while documents.count > Self.documentLimit, let oldest = order.first {
            order.removeFirst()
            guard documents.removeValue(forKey: oldest) != nil else { continue }
            let prefix = "\(oldest):"
            pipelines = pipelines.filter { !$0.key.hasPrefix(prefix) }
            missing = missing.filter { !$0.hasPrefix(prefix) }
        }
    }

    func pipeline(_ name: String, library key: Int? = nil, instanced: Bool = false) -> Pipeline? {
        let id = (key.map { "\($0):" } ?? "") + (instanced ? "instance:" : "") + name
        if let known = pipelines[id] { return known }
        guard !missing.contains(id), instanced || !hidden.contains(name) else { return nil }
        let fragment: Function?
        if let key {
            guard let document = documents[key] else { return nil }
            guard let own = find(document, name) else { return pipeline(name, instanced: instanced) }
            fragment = own
        } else {
            fragment = shared.lazy.compactMap { self.find($0, name) ?? self.find($0, "loom_" + name) }.first
        }
        guard let made = fragment.flatMap({ build($0, instanced) }) else {
            missing.insert(id)
            return nil
        }
        pipelines[id] = made
        return made
    }
}
