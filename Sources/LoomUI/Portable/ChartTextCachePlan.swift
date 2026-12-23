import Foundation
import LoomGeometry

struct LoomChartTextCachePlan: Hashable {
    static let entryLimit = 1024
    static let byteLimit = 4 << 20

    let size: CGFloat
    let rounded: Bool
    let scale: CGFloat

    init(size: CGFloat, rounded: Bool, scale: CGFloat) {
        self.size = size
        self.rounded = rounded
        self.scale = scale.isFinite ? max(1, scale) : 1
    }

    func pixelDimensions(layoutSize: CGSize) -> (width: Int, height: Int)? {
        let width = ceil(layoutSize.width * scale)
        let height = ceil(layoutSize.height * scale)
        guard width > 0, height > 0, width < CGFloat(Int.max), height < CGFloat(Int.max) else { return nil }
        return (Int(width), Int(height))
    }

    func layoutSize(pixelSize: CGSize) -> CGSize {
        func points(_ pixels: CGFloat) -> CGFloat {
            let upper = ceil(pixels / scale)
            return upper * scale > pixels ? upper - 1 : upper
        }
        return CGSize(width: points(pixelSize.width), height: points(pixelSize.height))
    }

    static func baselineY(ascent: CGFloat) -> CGFloat {
        ascent.isFinite ? ceil(ascent) + 0.5 : 0.5
    }

    static func shouldEvict(count: Int) -> Bool {
        count >= entryLimit
    }
}
