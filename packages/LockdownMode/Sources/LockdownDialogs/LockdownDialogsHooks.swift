import Foundation
import LoomCore
import PlatformServices

public enum LockdownDialogsHooks {
    public typealias RadialDust = (LoomHost, LoomHost, CGPoint, @escaping () -> Void, @escaping () -> Void) -> (() -> Void)
    private(set) static var startRadialDust: RadialDust?
    private(set) static var renderLockFrames: (Int) -> [PlatformImage?] = { _ in [] }

    public static func install(startRadialDust: @escaping RadialDust, renderLockFrames: @escaping (Int) -> [PlatformImage?]) {
        self.startRadialDust = startRadialDust
        self.renderLockFrames = renderLockFrames
    }
}
