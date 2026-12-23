import CProbe
import Foundation
import LoomCompiler
@_spi(LoomTools) import LoomCore
import LoomTelegram

setvbuf(stdout, nil, _IOLBF, 0)
let mode = CommandLine.arguments[1]
let app = URL(fileURLWithPath: CommandLine.arguments[2])
let folder = URL(fileURLWithPath: CommandLine.arguments[3])

func cpu() -> Double {
    var t = timespec()
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &t)
    return Double(t.tv_sec) * 1000 + Double(t.tv_nsec) / 1e6
}

func timed<T>(_ name: String, _ body: () throws -> T) rethrows -> T {
    let start = cpu()
    let result = try body()
    print("before the window: \(name) \(String(format: "%.1f", cpu() - start)) ms")
    return result
}

var sources: [String: URL] = [:]
let packages = app.appendingPathComponent("packages")
for case let url as URL in FileManager.default.enumerator(at: packages, includingPropertiesForKeys: nil)! where url.pathExtension == "loom" && url.path.contains("/Loom/") && url.path.contains("/Sources/") && !url.path.hasPrefix(packages.path + "/Loom/") {
    sources[url.deletingPathExtension().lastPathComponent] = url
}
let names = try String(contentsOf: app.appendingPathComponent("tools/arena/screens.txt"), encoding: .utf8).split(separator: "\n").map(String.init)

if mode == "compile" {
    LoomHostProfile.current = .telegram
    let registry = timed("libraries") { LoomHostProfile.telegram.libraries() }
    let text = timed("prelude text") { LoomHostProfile.telegram.prelude ?? "" }
    let prelude = try timed("prelude parse") { try LoomCompiler.PreparedPrelude(text) }
    var failed = 0
    timed("378 documents") {
        for name in names {
            let id = String(name.split(separator: "@")[0])
            guard let file = sources[id] else { print("no source \(id)"); failed += 1; continue }
            let base = file.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            do {
                let document = try LoomCompiler.compile(
                    String(contentsOf: file, encoding: .utf8), prelude: prelude, libraries: registry, trust: .app,
                    resources: LoomSVG.fileResolver(base: base),
                    modules: { path, importer in
                        let from = importer.map { URL(fileURLWithPath: $0).deletingLastPathComponent() } ?? base
                        let url = from.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
                        return LoomModuleSource(id: url.path, text: try String(contentsOf: url, encoding: .utf8))
                    })
                try document.encoded().write(to: folder.appendingPathComponent(id + ".doc"))
            } catch {
                failed += 1
                print("not compiled \(id): \(error)")
            }
        }
    }
    print("compiled \(names.count - failed) of \(names.count)")
    exit(0)
}

struct Entry {
    let name: String
    let document: Document
    let scenario: LoomScenario
    let size: CGSize
}

let registry = LoomTelegramLibraries.registry()
var entries: [Entry] = []
for name in names {
    let parts = name.split(separator: "@", maxSplits: 1).map(String.init)
    guard let data = try? Data(contentsOf: folder.appendingPathComponent(parts[0] + ".doc")), let file = sources[parts[0]] else { continue }
    do {
        let document = try Document(data: data, limits: .bundled)
        let scenario = try LoomScenarioFile.load(beside: file).resolve(parts.count > 1 ? parts[1] : nil)
        func side(_ key: String, _ own: Double?, _ fallback: Double) -> Double { own ?? document.meta[key]?.asDouble.flatMap { (1...2048).contains($0) ? $0 : nil } ?? fallback }
        entries.append(Entry(name: name, document: document, scenario: scenario, size: CGSize(width: side("width", scenario.width, 400), height: side("height", scenario.height, 700))))
    } catch {
        print("not loaded \(name): \(error)")
    }
}
print("\(entries.count) screens loaded")

var problems: [String: String] = [:]
var counting = false
var spent = 0.0

func open(_ entry: Entry) {
    let mocks = LoomMockSession(recordCalls: false)
    let libraries = mocks.libraries(registry, document: entry.document, responses: entry.scenario.libraries)
    if counting { probe_toggle() }
    let start = cpu()
    let session = LoomLayoutSession(document: entry.document, state: entry.scenario.state, measurer: Measurer(), libraries: libraries, trust: .app, visibleRowsOnly: true)
    let runtime = session.runtime
    runtime.developerTimerClock = { [weak mocks] kind, seconds, fire in mocks?.scheduleTimer(kind, seconds: seconds, fire: fire) }
    runtime.activateSources()
    func settle() { _ = session.layout(in: entry.size) }
    settle()
    do {
        try mocks.advance(0, settle: settle)
        for action in entry.scenario.actions {
            guard let (command, value) = action.fixtureFields?.first else { continue }
            if command == "advance" { try mocks.advance(value.asDouble ?? 0, settle: settle) }
            if command == "handle", let handler = value.asString ?? value.fixtureFields?["name"]?.asString {
                _ = runtime.handle(handler, value.fixtureFields?["args"]?.asList ?? [])
                settle()
            }
        }
    } catch { problems[entry.name] = String(describing: error) }
    for _ in 0..<45 { _ = runtime.flush() }
    if !entry.scenario.update.isEmpty {
        for (slot, value) in entry.scenario.update.sorted(by: { $0.key < $1.key }) { runtime.set(slot, value) }
        settle()
    }
    var best: Element?
    runtime.root.forEachDescendant { if $0.kind == .scroll, $0.maxScrollOffset > 0, $0.frame.width * $0.frame.height > (best.map { $0.frame.width * $0.frame.height } ?? 0) { best = $0 } }
    if let best {
        var step: CGFloat = 70
        for _ in 0..<60 {
            if best.scrollOffset.y + step < 0 || best.scrollOffset.y + step > best.maxScrollOffset { step = -step }
            best.scrollOffset.y = max(0, min(best.maxScrollOffset, best.scrollOffset.y + step))
            settle()
        }
    }
    spent += cpu() - start
    if counting { probe_toggle() }
    withExtendedLifetime((session, mocks)) {}
}

func pass() -> Double {
    spent = 0
    for entry in entries { open(entry) }
    return spent
}

func limits(_ documents: Int, _ bytes: Int) {
    LoomDocumentCache.purge()
    LoomDocumentCache.documentLimit = documents
    LoomDocumentCache.byteLimit = bytes
}

func warm() { for entry in entries { open(entry); open(entry) } }
func report(_ name: String, since old: LoomDocumentCache.Statistics) {
    let now = LoomDocumentCache.statistics
    print("\(name): documents \(now.documents), kernels \(now.kernels), failed \(now.failedKernels), bytes \(now.bytes), hits +\(now.hits - old.hits), built +\(now.misses - old.misses), evictions +\(now.evictions - old.evictions)")
}

let usual = (LoomDocumentCache.documentLimit, LoomDocumentCache.byteLimit)
print("engine limits: \(usual)")

if mode == "stats" {
    print("screen\texprs\tnodes\tfunctions\tstate\tkernels\tfailed\tbytes\tcold ms\twarm ms")
    for entry in entries {
        limits(4096, 1 << 30)
        spent = 0
        open(entry)
        let cold = spent
        let s = LoomDocumentCache.statistics
        spent = 0
        for _ in 0..<5 { open(entry) }
        let d = entry.document
        print("\(entry.name)\t\(d.exprs.count)\t\(d.nodes.count)\t\(d.functions.count)\t\(d.state.count)\t\(s.kernels)\t\(s.failedKernels)\t\(s.bytes)\t\(String(format: "%.3f", cold))\t\(String(format: "%.3f", spent / 5))")
    }
    for (name, documents, bytes) in [("usual", usual.0, usual.1), ("documents only", 4096, usual.1), ("16 MB", 4096, 16 << 20), ("raised", 4096, 1 << 30)] {
        limits(documents, bytes)
        let heap = probe_heap()
        warm()
        let old = LoomDocumentCache.statistics
        _ = pass()
        report("round with limits \(name)", since: old)
        print("  heap held after the round: \((probe_heap() - heap) / 1024) KB")
    }
    LoomDocumentCache.purge()
    var times: [String: [Double]] = [:]
    for _ in 0..<9 {
        for (name, documents) in [("usual", usual.0), ("raised", 4096)] {
            limits(documents, documents == 4096 ? 1 << 30 : usual.1)
            warm()
            times[name, default: []].append(pass())
        }
    }
    for (name, values) in times.sorted(by: { $0.key < $1.key }) { print("cpu ms of a round, \(name): \(values.sorted().map { String(format: "%.1f", $0) })") }
}

if mode == "count" {
    warm()
    counting = true
    probe_start()
    var old = LoomDocumentCache.statistics
    _ = pass()
    probe_dump("usual")
    report("usual", since: old)
    probe_stop()
    counting = false
    limits(4096, 1 << 30)
    warm()
    counting = true
    probe_start()
    old = LoomDocumentCache.statistics
    _ = pass()
    probe_dump("raised")
    report("raised", since: old)
    probe_stop()
}
print("problems \(problems.count)")
for (name, text) in problems.sorted(by: { $0.key < $1.key }) { print("  \(name): \(text)") }
