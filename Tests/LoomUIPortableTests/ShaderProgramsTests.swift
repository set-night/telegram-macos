import XCTest
@testable import LoomUI

final class ShaderProgramsTests: XCTestCase {
    private typealias Library = [String: String]

    private final class Bench {
        var built: [String] = []
        var compiles: [(Library?, String?) -> Void] = []
        var ready: [String] = []
        private(set) lazy var programs = LoomShaderPrograms<Library, String, String>(hidden: ["hidden", "loom_hidden"], find: { $0[$1] }, build: { [unowned self] in
            self.built.append($0)
            return $0.hasPrefix("bad") ? nil : $0 + ($1 ? "+instanced" : "")
        })

        func request(_ program: String, embedded: Library? = nil, as name: String = "") -> Int {
            programs.document(program, embedded: { embedded }, compile: { self.compiles.append($0) }, ready: { self.ready.append(name) })
        }
    }

    func testTheNewestBundleWinsAndBuiltInsHaveAPrefix() {
        let bench = Bench(), programs = bench.programs
        XCTAssertNil(programs.pipeline("wave"))
        programs.add(["wave": "old wave", "loom_wave": "prefixed wave", "loom_tint": "tint"])
        XCTAssertEqual(programs.pipeline("wave"), "old wave", "a new bundle is searched for what was missing")
        XCTAssertEqual(programs.pipeline("tint"), "tint")
        programs.add(["wave": "new wave", "glow": "glow"])
        XCTAssertEqual(programs.pipeline("wave"), "old wave", "a finished pipeline stays")
        XCTAssertEqual(programs.pipeline("wave", instanced: true), "new wave+instanced")
        XCTAssertEqual(programs.function("wave"), "new wave")
        XCTAssertNil(programs.function("tint"), "only pipelines look for the prefix")
        XCTAssertEqual(bench.built, ["old wave", "tint", "new wave"])
    }

    func testHiddenAndBrokenShadersMakeNoPipeline() {
        let bench = Bench(), programs = bench.programs
        programs.add(["hidden": "hidden", "broken": "bad"])
        XCTAssertNil(programs.pipeline("hidden"))
        XCTAssertEqual(programs.pipeline("hidden", instanced: true), "hidden+instanced")
        XCTAssertNil(programs.pipeline("broken"))
        XCTAssertNil(programs.pipeline("broken"))
        XCTAssertEqual(bench.built, ["hidden", "bad"], "what failed is not tried again")
        programs.add([:])
        XCTAssertNil(programs.pipeline("broken"))
        XCTAssertEqual(bench.built.count, 3)
    }

    func testADocumentCompilesOnceAndTellsEveryoneWhoWaits() {
        let bench = Bench()
        let key = bench.request("a", as: "first")
        XCTAssertEqual(bench.request("a", as: "second"), key)
        XCTAssertNotEqual(bench.request("b", as: "other"), key)
        XCTAssertEqual(bench.compiles.count, 2)
        XCTAssertNil(bench.programs.pipeline("own", library: key), "not compiled yet")
        bench.compiles[0](["own": "own a"], nil)
        XCTAssertEqual(bench.ready, ["first", "second"])
        XCTAssertEqual(bench.programs.pipeline("own", library: key), "own a")
        XCTAssertEqual(bench.request("a", as: "late"), key)
        XCTAssertEqual(bench.compiles.count, 2)
        XCTAssertEqual(bench.ready, ["first", "second"])
    }

    func testAFailedDocumentIsNotCompiledAgain() {
        let bench = Bench()
        bench.programs.add(["wave": "wave"])
        let key = bench.request("a", as: "a"), quiet = bench.request("b")
        bench.compiles[0](nil, "line 3")
        bench.compiles[1](nil, nil)
        XCTAssertEqual(bench.programs.failures, [key: "line 3", quiet: "compile failed"])
        XCTAssertEqual(bench.ready, [])
        XCTAssertEqual(bench.request("a"), key)
        XCTAssertEqual(bench.compiles.count, 2)
        XCTAssertNil(bench.programs.pipeline("wave", library: key))
    }

    func testADocumentWithItsLibraryNeedsNoCompiler() {
        let bench = Bench(), programs = bench.programs
        programs.add(["wave": "shared", "loom_tint": "tint"])
        let key = bench.request("a", embedded: ["wave": "own", "hidden": "own hidden"])
        XCTAssertTrue(bench.compiles.isEmpty)
        XCTAssertEqual(programs.pipeline("wave", library: key), "own")
        XCTAssertEqual(programs.pipeline("wave", library: key, instanced: true), "own+instanced")
        XCTAssertEqual(programs.pipeline("wave"), "shared")
        XCTAssertEqual(programs.pipeline("tint", library: key), "tint", "the rest comes from the bundles")
        XCTAssertEqual(programs.pipeline("tint", library: key, instanced: true), "tint+instanced")
        XCTAssertNil(programs.pipeline("hidden", library: key))
        XCTAssertEqual(programs.function("wave", library: key), "own")
        XCTAssertEqual(programs.function("loom_tint", library: key), "tint")
        XCTAssertEqual(programs.function("wave", library: 1), "shared")
    }

    func testADocumentThatWentAwayIsCompiledAgain() {
        let bench = Bench()
        let key = bench.request("a", as: "first")
        bench.compiles[0](["own": "own a"], nil)
        for i in 0..<16 { _ = bench.request("\(i)", embedded: [:]) }
        XCTAssertNil(bench.programs.pipeline("own", library: key))
        XCTAssertEqual(bench.request("a", as: "again"), key)
        XCTAssertEqual(bench.compiles.count, 2)
        bench.compiles[1](["own": "own a"], nil)
        XCTAssertEqual(bench.ready, ["first", "again"])
        XCTAssertEqual(bench.programs.pipeline("own", library: key), "own a")
    }

    func testSixteenDocumentsStayAndTheLongestUnusedGoes() {
        let bench = Bench(), programs = bench.programs
        let keys = (0..<16).map { bench.request("\($0)", embedded: ["own": "own \($0)", "broken": "bad \($0)"]) }
        for key in keys.prefix(2) {
            XCTAssertNotNil(programs.pipeline("own", library: key))
            XCTAssertNil(programs.pipeline("broken", library: key))
        }
        XCTAssertEqual(bench.request("0"), keys[0])
        let before = bench.built.count
        let more = bench.request("16", embedded: ["own": "own 16"])
        XCTAssertEqual(programs.pipeline("own", library: keys[0]), "own 0")
        XCTAssertEqual(bench.built.count, before, "the pipelines of the others stay")
        XCTAssertNotNil(programs.pipeline("own", library: more))
        XCTAssertNil(programs.pipeline("own", library: keys[1]), "its pipelines go too")
        XCTAssertEqual(programs.pipeline("own", library: keys[0]), "own 0")
        XCTAssertEqual(programs.pipeline("own", library: keys[2]), "own 2")
        let built = bench.built.count
        XCTAssertEqual(bench.request("1", embedded: ["own": "again", "broken": "fixed"]), keys[1])
        XCTAssertEqual(programs.pipeline("own", library: keys[1]), "again")
        XCTAssertEqual(programs.pipeline("broken", library: keys[1]), "fixed", "what was missing in the old copy is forgotten")
        XCTAssertNil(programs.pipeline("broken", library: keys[0]))
        XCTAssertEqual(bench.built.count, built + 2)
        XCTAssertNil(programs.pipeline("own", library: keys[2]))
    }
}
