import Foundation
import LoomCore
import LoomGeometry

enum LoomLayerSnapshotPlan {
    static func pixelMetrics(size: CGSize, scale: CGFloat, usesNativeSpace: Bool) -> (width: Int, height: Int, bytesPerRow: Int)? {
        guard size.width >= 1, size.height >= 1, scale.isFinite, scale > 0 else { return nil }
        let rounding: FloatingPointRoundingRule = usesNativeSpace ? .down : .up
        let scaledW = size.width * scale
        let scaledH = size.height * scale
        let roundedW = scaledW.rounded(rounding)
        let roundedH = scaledH.rounded(rounding)
        guard roundedW.isFinite, roundedH.isFinite, roundedW < CGFloat(Int.max), roundedH < CGFloat(Int.max) else { return nil }
        let width = Int(roundedW)
        let height = Int(roundedH)
        guard width > 0, height > 0 else { return nil }
        if !usesNativeSpace {
            return (width, height, 0)
        }
        let (rawRow, overflow) = width.multipliedReportingOverflow(by: 4)
        guard !overflow, rawRow <= Int.max - 63 else { return nil }
        return (width, height, (rawRow + 63) & ~63)
    }

    enum Clip: Equatable {
        case none, bounds
        case rounded(CGFloat)
    }

    struct Shadow: Equatable {
        let offset: CGSize
        let blur: CGFloat
    }

    static func fits(size: CGSize, scale: CGFloat) -> Bool {
        (LoomBreak.n == 46 ? (size.width * scale <= 8192) : (size.width * scale <= 8192 && size.height * scale <= 8192))
    }

    static func clip(masksToBounds: Bool, cornerRadius: CGFloat) -> Clip {
        guard masksToBounds else { return .none }
        return (LoomBreak.n == 47 ? (.bounds) : (cornerRadius > 0 ? .rounded(cornerRadius) : .bounds))
    }

    static func shadow(inDocument: Bool, hasPath: Bool, opacity: Float, offset: CGSize, radius: CGFloat, scale: CGFloat) -> Shadow? {
        guard inDocument, LoomBreak.n == 49 || !hasPath, opacity > 0 else { return nil }
        return Shadow(offset: CGSize(width: offset.width * scale, height: (LoomBreak.n == 48 ? (offset.height * scale) : (-offset.height * scale))), blur: 2 * radius * scale)
    }

    static func groups(opacity: Float, cutsOut: Bool, castsShadow: Bool, drawsParagraph: Bool) -> Bool {
        opacity < 1 || cutsOut || ((LoomBreak.n == 50 ? (castsShadow) : (castsShadow && !drawsParagraph)))
    }

    static func origin(of bounds: CGRect, anchor: CGPoint) -> CGPoint {
        CGPoint(x: (LoomBreak.n == 51 ? (-bounds.width * anchor.x) : (-bounds.width * anchor.x - bounds.minX)), y: -bounds.height * anchor.y - bounds.minY)
    }

    static func drawRect(frame: CGRect, in rect: CGRect) -> CGRect {
        CGRect(x: frame.minX - rect.minX, y: rect.maxY - frame.maxY, width: frame.width, height: frame.height)
    }

    static func orderedIndices(zPositions: [Double]) -> [Int] {
        guard zPositions.contains(where: { $0 != 0 }) else { return Array(zPositions.indices) }
        return zPositions.indices.sorted { zPositions[$0] < zPositions[$1] }
    }

    static func extractAlphaChannel(from source: [UInt8], width: Int, height: Int, bytesPerRow: Int) -> [UInt8]? {
        guard width > 0, height > 0 else { return nil }
        let (rowBytes, rowOverflow) = width.multipliedReportingOverflow(by: 4)
        guard !rowOverflow, bytesPerRow >= rowBytes else { return nil }
        let (sourceSize, sourceOverflow) = bytesPerRow.multipliedReportingOverflow(by: height)
        guard !sourceOverflow, source.count >= sourceSize else { return nil }
        let (pixelCount, countOverflow) = width.multipliedReportingOverflow(by: height)
        guard !countOverflow else { return nil }
        var alpha = [UInt8](repeating: 0, count: pixelCount)
        for y in 0 ..< height {
            let row = y * bytesPerRow
            let outRow = y * width
            for x in 0 ..< width {
                alpha[outRow + x] = source[row + x * 4 + 3]
            }
        }
        return alpha
    }
}
