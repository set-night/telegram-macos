import LoomCompiler
import XCTest
@testable import LoomCore
@testable import LoomUI

final class ShaderTextureSlotsTests: XCTestCase {
    private final class Texture {}

    private func slot(_ fields: [String: Value] = ["asset": .string("a")]) throws -> LoomShaderTextureSlot<Texture, String> {
        LoomShaderTextureSlot(try XCTUnwrap(LoomShaderTextureSpec(.record(LoomRecord(fields)))))
    }

    func testATextureIsBuiltOnceForEachKey() throws {
        let slot = try slot(), made = Texture()
        XCTAssertTrue(slot.needsTexture(for: 1))
        let revision = slot.begin()
        XCTAssertTrue(slot.preparing)
        XCTAssertFalse(slot.needsTexture(for: 1))
        XCTAssertTrue(slot.finish(made, for: 1, revision: revision))
        XCTAssertFalse(slot.preparing)
        XCTAssertTrue(slot.texture === made)
        XCTAssertFalse(slot.isOutdated(by: 1))
        XCTAssertFalse(slot.needsTexture(for: 1))
        XCTAssertTrue(slot.needsTexture(for: 2))
    }

    func testAKeyThatChangesDuringTheBuildAsksForAnother() throws {
        let slot = try slot()
        XCTAssertTrue(slot.needsTexture(for: 1))
        let revision = slot.begin()
        XCTAssertFalse(slot.needsTexture(for: 2))
        XCTAssertTrue(slot.finish(Texture(), for: 1, revision: revision))
        XCTAssertTrue(slot.isOutdated(by: 1))
        XCTAssertTrue(slot.needsTexture(for: 2))
    }

    func testAClearedSlotDropsTheTextureInTheMaking() throws {
        let slot = try slot()
        XCTAssertFalse(slot.clear())
        XCTAssertTrue(slot.needsTexture(for: 1))
        let revision = slot.begin()
        XCTAssertFalse(slot.clear())
        XCTAssertFalse(slot.finish(Texture(), for: 1, revision: revision))
        XCTAssertNil(slot.texture)
        XCTAssertFalse(slot.preparing)
        XCTAssertTrue(slot.needsTexture(for: 1))
        XCTAssertTrue(slot.finish(Texture(), for: 1, revision: slot.begin()))
        XCTAssertTrue(slot.clear())
        XCTAssertNil(slot.texture)
        XCTAssertTrue(slot.isOutdated(by: 1))
        XCTAssertTrue(slot.needsTexture(for: 1))
    }

    func testASharedTextureCountsAsBuilt() throws {
        let slot = try slot(), shared = Texture()
        XCTAssertTrue(slot.needsTexture(for: 1))
        slot.adopt(shared, for: 1)
        XCTAssertTrue(slot.texture === shared)
        XCTAssertFalse(slot.needsTexture(for: 1))
    }

    func testOnlyTheFirstSharedTextureIsBuiltAtOnce() throws {
        let atlas = try slot(["glyphs": .string("12")])
        XCTAssertTrue(atlas.awaitsFirstAtlas)
        XCTAssertTrue(atlas.buildsAtOnce)
        let revision = atlas.begin()
        XCTAssertFalse(atlas.awaitsFirstAtlas)
        XCTAssertTrue(atlas.finish(Texture(), for: 1, revision: revision))
        XCTAssertFalse(atlas.awaitsFirstAtlas)
        XCTAssertFalse(atlas.buildsAtOnce)
        let smooth = try slot(["asset": .string("a"), "filter": .string("trilinear")])
        XCTAssertFalse(smooth.awaitsFirstAtlas)
        XCTAssertTrue(smooth.buildsAtOnce)
        XCTAssertFalse(try slot().buildsAtOnce)
    }

    func testAnAtlasIsLaidOutAgainOnlyWhenItsKeyChanges() {
        let atlases = LoomGlyphAtlases<String>()
        var asked = 0, made = 0
        func resolve(_ held: LoomGlyphAtlases<String>.Held?, theme: Int, scale: CGFloat = 2, key: Int, layout: String? = "layout") -> LoomGlyphAtlases<String>.Held? {
            atlases.resolve(held, theme: theme, scale: scale, key: { asked += 1; return key }, make: { made += 1; return layout })
        }
        let first = resolve(nil, theme: 1, key: 5)
        XCTAssertEqual([asked, made, atlases.resolutions], [1, 1, 1])
        XCTAssertEqual(first?.key, 5)
        _ = resolve(first, theme: 1, key: 6)
        XCTAssertEqual([asked, made, atlases.resolutions], [1, 1, 1])
        let restyled = resolve(first, theme: 2, key: 5)
        XCTAssertEqual([asked, made, atlases.resolutions], [2, 1, 2])
        _ = resolve(restyled, theme: 2, key: 5)
        XCTAssertEqual(asked, 2)
        XCTAssertEqual(resolve(restyled, theme: 2, scale: 1, key: 7, layout: "small")?.layout, "small")
        XCTAssertEqual([asked, made, atlases.resolutions], [3, 2, 3])
        XCTAssertEqual(resolve(nil, theme: 9, key: 7, layout: "unused")?.layout, "small")
        XCTAssertEqual(made, 2)
        XCTAssertNil(resolve(first, theme: 3, key: 8, layout: nil))
        XCTAssertEqual(atlases.resolutions, 4)
    }

    func testLayoutsStartOverAfterThirtyTwo() {
        let atlases = LoomGlyphAtlases<Int>()
        var made = 0
        func resolve(_ key: Int) { _ = atlases.resolve(nil, theme: 0, scale: 1, key: { key }, make: { made += 1; return key }) }
        for key in 0..<32 { resolve(key) }
        resolve(0)
        XCTAssertEqual(made, 32)
        resolve(32)
        XCTAssertEqual(made, 33)
        resolve(32)
        XCTAssertEqual(made, 33)
        resolve(0)
        XCTAssertEqual(made, 34)
    }

    func testFourSmoothTexturesOutliveTheirViews() {
        let shared = LoomSharedTextures<Texture>()
        for key in 0..<5 { shared.share(Texture(), key: key, keeps: true) }
        XCTAssertNil(shared.texture(for: 0, keeps: false))
        XCTAssertNotNil(shared.texture(for: 1, keeps: true))
        shared.share(Texture(), key: 5, keeps: true)
        XCTAssertNotNil(shared.texture(for: 1, keeps: false))
        XCTAssertNil(shared.texture(for: 2, keeps: false))
        shared.share(Texture(), key: 6, keeps: false)
        XCTAssertNil(shared.texture(for: 6, keeps: false))
        XCTAssertNotNil(shared.texture(for: 3, keeps: false))
    }

    func testShowingOneTextureAgainPushesNoOtherOut() {
        let shared = LoomSharedTextures<Texture>()
        for key in 0..<4 { shared.share(Texture(), key: key, keeps: true) }
        for _ in 0..<3 { XCTAssertNotNil(shared.texture(for: 3, keeps: true)) }
        for key in 0..<4 { XCTAssertNotNil(shared.texture(for: key, keeps: false)) }
    }

    func testASharedTextureStaysWhileSomeoneShowsIt() {
        let shared = LoomSharedTextures<Texture>(), shown = Texture()
        shared.share(shown, key: 0, keeps: false)
        for key in 1..<80 { shared.share(Texture(), key: key, keeps: false) }
        XCTAssertTrue(shared.texture(for: 0, keeps: false) === shown)
    }

    func testAnElementIsSampledOnlyWhenAllOfItMayBeSeen() throws {
        let runtime = LoomRuntime(document: try LoomCompiler.compile("""
        VStack {
            VStack { Rect().id("inner") }.id("card")
            VStack { Rect().preventsCapture().id("secret") }.id("holder")
            VStack { Rect().id("covered") }.hidden().id("closed")
            VStack { Rect().id("shader") }.id("frame")
        }.id("page")
        """), trust: .app)
        _ = runtime.flush()
        func find(_ id: String) throws -> Element {
            var found = runtime.root.style.id == id ? runtime.root : nil
            runtime.root.forEachDescendant { if $0.style.id == id { found = $0 } }
            return try XCTUnwrap(found, id)
        }
        let shader = try find("shader")
        for (id, admitted) in ["card": true, "inner": true, "secret": false, "holder": false, "covered": false, "closed": false, "shader": false, "frame": false, "page": false] {
            XCTAssertEqual(LoomShaderElementPolicy.admits(try find(id), consumer: shader), admitted, id)
        }
        XCTAssertFalse(LoomShaderElementPolicy.admits(try find("inner"), consumer: try find("card")))
        XCTAssertTrue(LoomShaderElementPolicy.admits(shader, consumer: nil))
    }

    func testAnElementIsSampledInWholePixels() {
        XCTAssertEqual(LoomShaderElementPolicy.pixels(CGSize(width: 10.2, height: 5), scale: 2)?.width, 21)
        XCTAssertEqual(LoomShaderElementPolicy.pixels(CGSize(width: 10.2, height: 5.1), scale: 2)?.height, 11)
        XCTAssertNil(LoomShaderElementPolicy.pixels(CGSize(width: CGFloat.infinity, height: 5), scale: 2))
        XCTAssertNil(LoomShaderElementPolicy.pixels(CGSize(width: 5, height: CGFloat.nan), scale: 2))
    }
}
