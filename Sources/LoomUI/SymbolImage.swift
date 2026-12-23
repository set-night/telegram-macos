import Foundation
import LoomCore

extension LoomSymbolStyle {
    static func of(_ e: Element, name: String) -> LoomSymbolStyle? {
        style(from: e.style.symbol, isSymbol: ImageLayer.isSymbolName(name))
    }

    static func fallback(_ e: Element, name: String) -> String? {
        fallback(from: e.style.symbol, isSymbol: ImageLayer.isSymbolName(name), available: { isAvailable(name) })
    }

    static func naturalSize(_ e: Element) -> CGSize? {
        guard #available(macOS 11.0, *) else { return nil }
        let name = e.style.image
        return naturalSize(of: name, value: e.style.symbol, isSymbol: ImageLayer.isSymbolName(name), fontWeight: e.effectiveFont.weight, sizes: .shared,
                           available: { isAvailable(name) }) { LoomImage(symbol: $0.name, size: $0.size, weight: LoomTheme.weight($0.weight))?.size }
    }

    static func rasterSize(_ e: Element, mode: String, scale: CGFloat) -> CGSize? {
        guard !mode.isEmpty, LoomImageTransform.nine(mode) == nil, LoomImageTransform.slice(mode) == nil, scale > 0, let natural = naturalSize(e) else { return nil }
        return rasterSize(natural: natural, mode: mode, hasSliceOrNine: false, scale: scale)
    }
}
