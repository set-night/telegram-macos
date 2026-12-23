import LoomCore
@testable import LoomUI
import XCTest

final class MaterialPlanTests: XCTestCase {
    private func plan(_ fields: [String: Value], dark: Bool = false, windowInactive: Bool = false, reduced: Bool = false) -> LoomMaterialPlan? {
        LoomMaterialPlan(.record(fields), themeIsDark: dark, windowInactive: windowInactive, reduced: { reduced })
    }

    private func key(_ material: Int = 1, inactive: Bool = false, behind: Bool = false) -> LoomMaterialKey {
        LoomMaterialKey(material: material, dark: false, reduced: false, inactive: inactive, behindWindow: behind)
    }

    func testMaterialNames() {
        let names = ["window": 0, "light": 1, "dark": 2, "titlebar": 3, "selection": 4, "menu": 5, "popover": 6, "ultraDark": 9, "hudWindow": 13]
        for (name, raw) in names { XCTAssertEqual(LoomMaterialTemplates.raw(name), raw, name) }
        XCTAssertNil(LoomMaterialTemplates.raw("glass"))
        XCTAssertEqual(names.values.filter(LoomMaterialTemplates.isFull).sorted(), [1, 2, 4, 5, 9])
    }

    func testOnlyAKnownMaterialNeedsAView() {
        XCTAssertNil(plan([:]))
        XCTAssertNil(plan(["material": .string("glass")]))
        XCTAssertNil(LoomMaterialPlan(.null, themeIsDark: true, windowInactive: true, reduced: { true }))
        XCTAssertEqual(plan(["material": .string("popover")])?.key, key(6))
    }

    func testTheAppearanceFollowsTheThemeUnlessItIsNamed() {
        XCTAssertEqual(plan(["material": .string("light")], dark: true)?.key.dark, true)
        XCTAssertEqual(plan(["material": .string("light")], dark: false)?.key.dark, false)
        XCTAssertEqual(plan(["material": .string("light"), "appearance": .string("light")], dark: true)?.key.dark, false)
        XCTAssertEqual(plan(["material": .string("light"), "appearance": .string("dark")], dark: false)?.key.dark, true)
        XCTAssertEqual(plan(["material": .string("light")], reduced: true)?.key.reduced, true)
    }

    func testOnlyAFollowingMaterialTurnsInactive() {
        let following: [String: Value] = ["material": .string("window"), "followsWindow": .bool(true)]
        XCTAssertEqual(plan(following, windowInactive: true)?.key.inactive, true)
        XCTAssertEqual(plan(following, windowInactive: false)?.key.inactive, false)
        XCTAssertEqual(plan(["material": .string("window")], windowInactive: true)?.key.inactive, false)
        XCTAssertEqual(plan(["material": .string("window")])?.followsWindow, false)
    }

    func testTheDefaultTintDependsOnTheMaterial() {
        XCTAssertEqual(plan(["material": .string("window")])?.tint, .shade)
        XCTAssertEqual(plan(["material": .string("light")])?.tint, .clear)
        XCTAssertEqual(plan(["material": .string("window"), "blending": .string("behindWindow")])?.tint, .clear)
        XCTAssertEqual(plan(["material": .string("window"), "blending": .string("behindWindow")])?.key.behindWindow, true)
        for name in ["window", "light"] {
            let tint = plan(["material": .string(name), "tint": .string("red")])?.tint
            XCTAssertEqual(tint, .color(.string("red")))
            XCTAssertEqual(tint?.value, .string("red"))
        }
        XCTAssertEqual(LoomMaterialPlan.Tint.shade.value, .null)
    }

    func testOnlyTheDefaultShadeClearsWhileInactive() {
        func clears(_ extra: [String: Value], material: String = "window") -> Bool? {
            plan(["material": .string(material), "followsWindow": .bool(true)].merging(extra) { $1 })?.clearsWhileInactive
        }
        XCTAssertEqual(clears([:]), true)
        XCTAssertEqual(clears(["followsWindow": .bool(false)]), false)
        XCTAssertEqual(clears(["tint": .string("red")]), false)
        XCTAssertEqual(clears(["blending": .string("behindWindow")]), false)
        XCTAssertEqual(clears([:], material: "dark"), false)
    }

    func testTheInactiveTintNeedsACapturedMaterial() {
        XCTAssertEqual(key(inactive: true).shown("red", inactiveTint: "clear", captured: true), "clear")
        XCTAssertEqual(key(inactive: true).shown("red", inactiveTint: "clear", captured: false), "red")
        XCTAssertEqual(key(inactive: true).shown("red", inactiveTint: nil, captured: true), "red")
        XCTAssertEqual(key().shown("red", inactiveTint: "clear", captured: true), "red")
    }

    func testAMissingTemplateFallsBackToAPlainerOne() {
        XCTAssertEqual(key().candidates, [key()])
        XCTAssertEqual(key(inactive: true).candidates, [key(inactive: true), key()])
        XCTAssertEqual(key(behind: true).candidates, [key(behind: true), key()])
        XCTAssertEqual(key(inactive: true, behind: true).candidates, [key(inactive: true, behind: true), key(behind: true), key(inactive: true), key()])
        let reduced = LoomMaterialKey(material: 3, dark: true, reduced: true, inactive: true, behindWindow: true)
        XCTAssertEqual(Set(reduced.candidates.map { [$0.material == 3, $0.dark, $0.reduced] }), [[true, true, true]])
        XCTAssertEqual(reduced.with(inactive: false), LoomMaterialKey(material: 3, dark: true, reduced: true, behindWindow: true))
    }

    func testWhichTemplatesKeepTheWholeView() {
        XCTAssertFalse(key(0).keepsWholeView)
        XCTAssertTrue(key(0, inactive: true).keepsWholeView)
        XCTAssertTrue(key(0, behind: true).keepsWholeView)
        XCTAssertTrue(key(4).keepsWholeView)
    }

    func testAFullStoreStartsOver() {
        var store = LoomMaterialStore<Int>()
        for i in 0..<16 { store[key(i)] = i }
        XCTAssertEqual((0..<16).compactMap { store[key($0)] }, Array(0..<16))
        store[key(3)] = nil
        XCTAssertNil(store[key(3)])
        store[key(20)] = 20
        XCTAssertEqual(store[key(0)], 0)
        store[key(21)] = 21
        XCTAssertNil(store[key(0)])
        XCTAssertNil(store[key(20)])
        XCTAssertEqual(store[key(21)], 21)

        var missing = LoomMaterialStore<Void>()
        XCTAssertFalse(missing.contains(key()))
        missing.insert(key())
        XCTAssertTrue(missing.contains(key()))
        missing.remove(key())
        XCTAssertFalse(missing.contains(key()))
    }

    func testThePoolReusesTheLastMaterialOfTheSameKey() {
        var pool = LoomMaterialPool<Int>()
        XCTAssertNil(pool.take(key()))
        pool.give(1, key())
        pool.give(2, key())
        pool.give(3, nil)
        XCTAssertNil(pool.take(key(inactive: true)))
        XCTAssertEqual([pool.take(key()), pool.take(key()), pool.take(key())], [2, 1, nil])
        for i in 0..<20 { pool.give(i, key()) }
        XCTAssertEqual(pool.take(key()), 15)
    }

    func testWhichShapeAMaterialTakes() {
        XCTAssertEqual(LoomMaterialEdge(.record(["edge": .string("material")])), .material)
        XCTAssertEqual(LoomMaterialEdge(.record(["edge": .string("layer")])), .layer)
        XCTAssertEqual(LoomMaterialEdge(.record(["edge": .string("other")])), .template)
        XCTAssertEqual(plan(["material": .string("dark"), "edge": .string("layer")])?.edge, .layer)
        XCTAssertTrue(LoomMaterialEdge.masksLayer(.record(["edge": .string("layer")])))
        XCTAssertFalse(LoomMaterialEdge.masksLayer(.record(["edge": .string("material")])))
    }

    func testAWindowIsInactiveOnlyIfItCouldBeKey() {
        func inactive(_ key: Bool, _ main: Bool, _ app: Bool, _ can: Bool) -> Bool {
            LoomMaterialPlan.isInactive(isKey: key, isMain: main, appIsActive: app, canBecomeKey: can)
        }
        XCTAssertTrue(inactive(false, false, true, true))
        XCTAssertTrue(inactive(false, true, false, true))
        XCTAssertFalse(inactive(false, true, true, true))
        XCTAssertFalse(inactive(true, false, false, true))
        XCTAssertFalse(inactive(false, false, false, false))
    }

    func testAShapeMovesOnlyFromAnEarlierSize() {
        var shape = LoomMaterialShape()
        func fit(_ width: CGFloat, _ radius: CGFloat, animated: Bool) -> [Bool] {
            let fit = shape.fit(CGSize(width: width, height: 40), radius: radius, animated: animated)
            return [fit.changed, fit.moves]
        }
        XCTAssertEqual(fit(100, 50, animated: true), [true, false])
        XCTAssertEqual(shape.radius, 20)
        XCTAssertEqual(fit(100, 30, animated: true), [false, false])
        XCTAssertEqual(fit(100, 10, animated: true), [true, true])
        XCTAssertEqual(fit(120, 10, animated: false), [true, false])
        XCTAssertEqual(shape.size, CGSize(width: 120, height: 40))
        XCTAssertEqual(fit(120, -5, animated: true), [true, true])
        XCTAssertEqual(shape.radius, 0)
    }
}
