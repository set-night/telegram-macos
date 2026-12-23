import XCTest
import LoomCore
@testable import LoomUI

final class SymbolImageModelTests: XCTestCase {
    func testInitClampsSizeAndDropsEmptyStrings() {
        XCTAssertNil(LoomSymbolStyle(.string("invalid")))

        let clamped = LoomSymbolStyle(.record([
            "size": .double(5000),
            "weight": .string(""),
            "fallback": .string("arrow.right")
        ]))
        XCTAssertEqual(clamped?.size, 1024)
        XCTAssertNil(clamped?.weight)
        XCTAssertEqual(clamped?.fallback, "arrow.right")

        let negative = LoomSymbolStyle(.record([
            "size": .double(-12),
            "weight": .string("semibold"),
            "fallback": .string("")
        ]))
        XCTAssertEqual(negative?.size, 0)
        XCTAssertEqual(negative?.weight, "semibold")
        XCTAssertNil(negative?.fallback)
    }

    func testStyleAndFallbackFiltering() {
        let value: Value = .record(["size": .double(16), "fallback": .string("fallback.icon")])
        var availabilityChecks = 0
        XCTAssertNil(LoomSymbolStyle.style(from: value, isSymbol: false))
        XCTAssertEqual(LoomSymbolStyle.style(from: value, isSymbol: true)?.size, 16)
        XCTAssertNil(LoomSymbolStyle.fallback(from: value, isSymbol: false, available: {
            availabilityChecks += 1
            return false
        }))
        XCTAssertEqual(availabilityChecks, 0)
        XCTAssertNil(LoomSymbolStyle.fallback(from: .record(["size": .double(16)]), isSymbol: true, available: {
            availabilityChecks += 1
            return false
        }))
        XCTAssertEqual(availabilityChecks, 0)
        XCTAssertEqual(LoomSymbolStyle.fallback(from: value, isSymbol: true, available: {
            availabilityChecks += 1
            return false
        }), "fallback.icon")
        XCTAssertEqual(availabilityChecks, 1)
        XCTAssertNil(LoomSymbolStyle.fallback(from: value, isSymbol: true, available: { true }))
    }

    func testRasterSizeAndDrawRect() {
        XCTAssertNil(LoomSymbolStyle.rasterSize(natural: CGSize(width: 10.2, height: 10.2), mode: "", hasSliceOrNine: false, scale: 2))
        XCTAssertNil(LoomSymbolStyle.rasterSize(natural: CGSize(width: 10.2, height: 10.2), mode: "fit", hasSliceOrNine: true, scale: 2))
        XCTAssertNil(LoomSymbolStyle.rasterSize(natural: CGSize(width: 10.2, height: 10.2), mode: "fit", hasSliceOrNine: false, scale: 0))
        XCTAssertEqual(LoomSymbolStyle.rasterSize(natural: CGSize(width: 10.1, height: 10.6), mode: "fit", hasSliceOrNine: false, scale: 2), CGSize(width: 10.5, height: 11))

        let grown = LoomSymbolStyle.drawRect(natural: CGSize(width: 10, height: 20), in: CGSize(width: 40, height: 40), shrinkOnly: false)
        XCTAssertEqual(grown, CGRect(x: 10, y: 0, width: 20, height: 40))

        let unscaled = LoomSymbolStyle.drawRect(natural: CGSize(width: 10, height: 20), in: CGSize(width: 40, height: 40), shrinkOnly: true)
        XCTAssertEqual(unscaled, CGRect(x: 15, y: 10, width: 10, height: 20))
    }

    private func symbol(size: Double = 18, weight: String? = nil) -> Value {
        var record: [String: Value] = ["size": .double(size)]
        if let weight { record["weight"] = .string(weight) }
        return .record(LoomRecord(record))
    }

    func testNaturalSizeIsMeasuredOncePerNameSizeAndWeight() {
        let sizes = LoomSymbolSizes()
        var measured: [LoomSymbolSizes.Key] = []
        func size(_ name: String, _ value: Value, font: String? = nil) -> CGSize? {
            LoomSymbolStyle.naturalSize(of: name, value: value, isSymbol: true, fontWeight: font, sizes: sizes, available: { true }) {
                measured.append($0)
                return CGSize(width: $0.size, height: 7)
            }
        }
        XCTAssertEqual(size("key", symbol(weight: "bold"), font: "medium"), CGSize(width: 18, height: 7))
        XCTAssertEqual(size("key", symbol(), font: "bold"), CGSize(width: 18, height: 7))
        XCTAssertEqual(measured, [.init(name: "key", size: 18, weight: "bold")])
        _ = size("key", symbol())
        _ = size("key", symbol(size: 20), font: "bold")
        _ = size("lock", symbol(weight: "bold"))
        XCTAssertEqual(measured.dropFirst(), [.init(name: "key", size: 18, weight: "regular"), .init(name: "key", size: 20, weight: "bold"), .init(name: "lock", size: 18, weight: "bold")])
    }

    func testWhatIsNoSymbolIsNotMeasured() {
        func size(_ value: Value, isSymbol: Bool = true, available: Bool = true) -> CGSize? {
            LoomSymbolStyle.naturalSize(of: "key", value: value, isSymbol: isSymbol, fontWeight: nil, sizes: LoomSymbolSizes(), available: { available }) { _ in
                CGSize(width: 10, height: 10)
            }
        }
        XCTAssertEqual(size(symbol()), CGSize(width: 10, height: 10))
        XCTAssertNil(size(.null))
        XCTAssertNil(size(symbol(size: 0)))
        XCTAssertNil(size(symbol(), isSymbol: false))
        XCTAssertNil(size(symbol(), available: false))
    }

    func testAnEmptyMeasurementIsTriedAgain() {
        let sizes = LoomSymbolSizes(), key = LoomSymbolSizes.Key(name: "key", size: 18, weight: "regular")
        for empty in [nil, CGSize(width: 0, height: 5), CGSize(width: 5, height: 0)] { XCTAssertNil(sizes.size(key) { _ in empty }) }
        XCTAssertEqual(sizes.size(key) { _ in CGSize(width: 3, height: 4) }, CGSize(width: 3, height: 4))
    }

    func testTheListOfSizesStartsOverWhenItIsFull() {
        let sizes = LoomSymbolSizes()
        var measured = 0
        func measure(_ size: Int) {
            _ = sizes.size(.init(name: "key", size: CGFloat(size), weight: "regular")) { measured += 1; return CGSize(width: $0.size, height: 1) }
        }
        for size in 1...256 { measure(size) }
        measure(1)
        XCTAssertEqual(measured, 256)
        measure(257)
        measure(257)
        XCTAssertEqual(measured, 257)
        measure(1)
        XCTAssertEqual(measured, 258)
    }
}
