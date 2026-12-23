import Foundation
import LoomCore
import PlatformServices

public struct LockdownDialogsHooks {
    public typealias RadialDust = (LoomHost, LoomHost, CGPoint, @escaping () -> Void, @escaping () -> Void) -> (() -> Void)
    public var startRadialDust: RadialDust
    public var renderLockFrames: (Int) -> [PlatformImage?]

    public init(startRadialDust: @escaping RadialDust = { _, _, _, _, done in done(); return {} },
                renderLockFrames: @escaping (Int) -> [PlatformImage?] = { _ in [] }) {
        self.startRadialDust = startRadialDust
        self.renderLockFrames = renderLockFrames
    }

    public private(set) static var shared = LockdownDialogsHooks()

    public static func install(_ hooks: LockdownDialogsHooks) {
        shared = hooks
    }
}
