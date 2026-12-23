import Foundation
import LoomGeometry

public enum LoomCheckboxMotionPlan {
    public static let fadeDuration: TimeInterval = 0.2
    public static let scaleDuration: TimeInterval = 0.3
    public static let mass: CGFloat = 5
    public static let stiffness: CGFloat = 900
    public static let damping: CGFloat = 88
    public static let hiddenScale: CGFloat = 0.2
    public static let maxCachedPivots = 16

    public static func hiddenTransform(pivot: CGPoint) -> LoomTransform3D {
        var transform = LoomTransform3D.identity.translatedBy(x: pivot.x, y: pivot.y, z: 0)
        transform = transform.scaledBy(x: hiddenScale, y: hiddenScale, z: 1)
        return transform.translatedBy(x: -pivot.x, y: -pivot.y, z: 0)
    }

    public static func pivot(imageSize: CGSize, scale: CGFloat) -> CGPoint {
        guard scale.isFinite, scale > 0, imageSize.width.isFinite, imageSize.height.isFinite else { return .zero }
        let halfW = imageSize.width / 2
        let halfH = imageSize.height / 2
        return CGPoint(
            x: (halfW * scale).rounded(.down) / scale - halfW,
            y: (halfH * scale).rounded(.down) / scale - halfH
        )
    }

    public static func springSpeed(settlingDuration: TimeInterval) -> Float {
        guard settlingDuration.isFinite, settlingDuration > 0, scaleDuration > 0 else { return 1 }
        return Float(settlingDuration / scaleDuration)
    }

    public static func shouldResetCache(currentCount: Int) -> Bool {
        currentCount >= maxCachedPivots
    }
}
