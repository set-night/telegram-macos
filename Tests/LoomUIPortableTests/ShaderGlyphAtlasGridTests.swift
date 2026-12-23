import LoomCore
@testable import LoomUI
import XCTest

final class ShaderGlyphAtlasGridTests: XCTestCase {
    func testSharedBaselineIncludesInkOverhangAndBlankAdvance() throws {
        var bounds = LoomGlyphAtlasGrid.Bounds()
        bounds.include(LoomLineMetrics(width: 12, trailingWhitespace: 0, ascent: 8, descent: 3, leading: 0),
                       ink: CGRect(x: -1.25, y: -2.5, width: 15.5, height: 11.75))
        bounds.include(LoomLineMetrics(width: 16, trailingWhitespace: 16, ascent: 7, descent: 2, leading: 0), ink: .null)
        let grid = try XCTUnwrap(bounds.grid(count: 17, scale: 2))
        XCTAssertEqual(grid.columns, 16)
        XCTAssertEqual(grid.rows, 2)
        XCTAssertEqual(grid.origin(at: 16).x, 5)
        XCTAssertEqual(grid.origin(at: 16).y, 50)
        XCTAssertEqual(grid.cell(at: 16, scale: 2), LoomAtlasCell(uv: [0, 0.5, 0.0625, 0.5], size: (19.5, 14.5), offset: (7.25, -3.25)))
    }

    func testPartlyEmptyRowCanExceedPixelBudget() throws {
        var bounds = LoomGlyphAtlasGrid.Bounds()
        bounds.include(LoomLineMetrics(width: 64.0625, trailingWhitespace: 0, ascent: 120, descent: 33, leading: 0),
                       ink: CGRect(x: 0, y: -1, width: 64, height: 87))
        let grid = try XCTUnwrap(bounds.grid(count: 17, scale: 2))
        XCTAssertEqual(grid.columns, 9)
        XCTAssertEqual(grid.rows, 2)
        let atlas = LoomShaderAtlas()
        atlas.orderedCells = (0..<17).map { grid.cell(at: $0, scale: 2) }
        let last = try XCTUnwrap(atlas.cell(index: 16, glyph: nil))
        atlas.glyphCells["$"] = last
        let instance = LoomShaderInstance(values: LoomShaderInstanceSpec.defaults, glyph: "$")
        let packed = LoomShaderInstance.pack([instance], shown: [], atlas: atlas)
        XCTAssertEqual(Array(packed[8..<12]), [7 / 9, 0.5, 1 / 9, 0.5])
        XCTAssertEqual(Array(packed[16..<20]), [-1, -121, 66.5, 155])
    }

    func testTallCellsMayNeedMoreThanSixteenColumns() throws {
        let grid = try XCTUnwrap(LoomGlyphAtlasGrid(count: 193, width: 32, height: 160, origin: (2, 120)))
        XCTAssertGreaterThan(grid.columns, 16)
        XCTAssertLessThanOrEqual(grid.pixelHeight, 2048)
        XCTAssertLessThanOrEqual(grid.pixelWidth * grid.pixelHeight, 1_048_576)
        let last = grid.origin(at: 192)
        XCTAssertLessThanOrEqual(last.x + 30, grid.pixelWidth)
        XCTAssertLessThanOrEqual(last.y + 40, grid.pixelHeight)
    }

    func testOutlineExcludesPaddingAndPreservesInkOrigin() throws {
        let grid = try XCTUnwrap(LoomGlyphAtlasGrid(count: 3, width: 16, height: 8, origin: (1, 1)))
        let cell = grid.outline(at: 2, rect: CGRect(x: -1.5, y: -3, width: 4, height: 2), width: 8, height: 4)
        XCTAssertEqual(cell, LoomAtlasCell(uv: [33 / 48, 0.125, 8 / 48, 0.5], size: (4, 2), offset: (0.5, -2)))
    }

    func testTextureLimitsAreStillHardLimits() {
        XCTAssertTrue(LoomShaderTextureLimits.valid(2048, 512))
        XCTAssertFalse(LoomShaderTextureLimits.valid(2048, 513))
        XCTAssertFalse(LoomShaderTextureLimits.valid(2049, 1))
        XCTAssertNil(LoomGlyphAtlasGrid(count: 0, width: 1, height: 1, origin: (0, 0)))
        XCTAssertNil(LoomGlyphAtlasGrid(count: 256, width: 65, height: 64, origin: (1, 1)))
        XCTAssertNil(LoomGlyphAtlasGrid(count: 1, width: Int.max, height: 1, origin: (0, 0)))
    }
}
