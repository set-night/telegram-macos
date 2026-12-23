import Foundation
import LoomCompiler
import LoomCore
import LoomTelegram

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let steps = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("steps.json"))) as! [[Any]]
let prelude = try LoomCompiler.PreparedPrelude(LoomPrelude.telegram)

func run(_ variant: String) throws -> [String: String] {
    let compiled = try LoomScreenBuild.compile(file: root.appendingPathComponent("\(variant)/Loom/instantPage.article.loom"), prelude: prelude, libraries: LoomTelegramLibraries.registry())
    let document = try Document(data: compiled.binary!, limits: .bundled)
    var failures: [String: String] = [:]
    for test in steps {
        let name = test[0] as! String
        let runtime = LoomRuntime(document: document, environment: DefaultEnvironment(), lazy: false, trust: .app)
        _ = runtime.flush()
        for (index, row) in (test[1] as! [[String]]).enumerated() {
            func exists(_ id: String) -> Bool {
                var found = false
                runtime.root.forEachDescendant { if $0.style.id == id { found = true } }
                return found
            }
            let ok: Bool
            switch row[0] {
            case "run": ok = runtime.handle(row[1]); _ = runtime.flush(); _ = runtime.flush()
            case "true": _ = runtime.handle(row[1]); _ = runtime.flush(); ok = runtime.value(of: "checkResult") == .bool(true); runtime.set("checkResult", .null)
            case "exists": ok = exists(row[1])
            default: ok = !exists(row[1])
            }
            if !ok { failures[name] = "step \(index) \(row)"; break }
        }
    }
    return failures
}

var wrong = 0
let expected = ["real": nil, "gif": 0, "height": 1, "blocked": 2] as [String: Int?]
for (variant, broken) in expected.sorted(by: { $0.key < $1.key }) {
    let failures = try run(variant)
    let names = steps.map { $0[0] as! String }
    print("== \(variant)")
    for (index, name) in names.enumerated() {
        let should = index == broken, did = failures[name]
        print(did == nil ? "  passed" : "  FAILED", name, did ?? "", should == (did != nil) ? "" : "<- unexpected")
        if should != (did != nil) { wrong += 1 }
    }
}
exit(wrong == 0 ? 0 : 1)
