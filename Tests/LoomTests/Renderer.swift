import Foundation
import LoomCore
@testable import LoomUI
final class Renderer {
    var trust = LoomTrust.app
    var theme = LoomTheme()
    var scale: CGFloat = 2
    var effectBudget: LoomEffectBudget?
    var emitterGate = LoomUserActionGate(runsPerAction: 4)
    var hostView: NSView?
    var dustFrozen = false
    let particleEmitters = NSHashTable<LoomEmitterLayer>.weakObjects()
    let mediaDust = NSHashTable<LoomMediaDustLayer>.weakObjects()
    var cubes: [ObjectIdentifier: CGFloat] = [:]
    var cubeSettles: [ObjectIdentifier: CGFloat] = [:]
    var materialTint: (value: Value, generation: Int, color: CGColor)?
    var themeGeneration = 0
    let followingMaterials = NSHashTable<LoomMaterial>.weakObjects()
    var windowInactive = false
    var materialPool: [LoomMaterialKey: [LoomMaterial]] = [:]
}
