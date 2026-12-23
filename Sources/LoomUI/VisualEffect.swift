import LoomCore
import LoomGeometry

public enum LoomMaterialWarmup {
    public static func warm(_ name: String, dark: Bool, behindWindow: Bool = false) {
        guard let material = LoomMaterialTemplates.raw(name) else { return }
        _ = LoomMaterialTemplates.data(LoomMaterialKey(material: material, dark: dark, behindWindow: behindWindow))
    }
}

extension Renderer {
    func applyMaterial(_ l: LoomLayer, _ e: Element) {
        guard let plan = LoomMaterialPlan(e.style.backdrop, themeIsDark: theme.isDark, windowInactive: windowInactive, reduced: LoomMaterialTemplates.reduceTransparency) else {
            if let m = l.surface?.material {
                recycleMaterial(m)
                l.surface?.material = nil
            }
            return
        }
        let surface = l.surfaceIfNeeded()
        let m = surface.material ?? materialPool.take(plan.key) ?? LoomMaterial()
        surface.material = m
        if m.root.superlayer !== l { l.insertSublayer(m.root, at: 0) }
        if m.followsWindow != plan.followsWindow {
            m.followsWindow = plan.followsWindow
            if plan.followsWindow { followingMaterials.add(m) } else { followingMaterials.remove(m) }
        }
        let tint = materialColor(plan.tint)
        m.activeTint = tint
        m.inactiveTint = plan.clearsWhileInactive ? LoomTheme.rgb(0, 0) : nil
        m.configure(key: plan.key, tint: tint, inactiveTint: m.inactiveTint)
        m.root.loomCopyCornerCurve(from: l)
        let followsLayer = plan.edge != .template
        let corners = followsLayer ? l.modelMaskedCorners : LoomCornerRadii.all
        if m.root.maskedCorners != corners { m.root.maskedCorners = corners }
        m.layout(size: l.bounds.size, radius: followsLayer ? l.modelCornerRadius : e.style.cornerRadius, curve: l.animating ? l.curve : nil)
        m.mask(plan.edge == .layer ? nil : Renderer.maskImage(e.style.mask, theme))
        if followsLayer, let shape = l.mask as? LoomPathLayer {
            if shape.contentsScale != l.contentsScale { shape.contentsScale = l.contentsScale }
            m.scaledShapeMask = true
        } else if m.scaledShapeMask {
            m.scaledShapeMask = false
            if let shape = l.mask as? LoomPathLayer, shape.contentsScale != 1 { shape.contentsScale = 1 }
        }
    }

    private func materialColor(_ tint: LoomMaterialPlan.Tint) -> CGColor {
        guard tint != .clear else { return LoomTheme.rgb(0, 0) }
        if let known = materialTint, known.value == tint.value, known.generation == themeGeneration { return known.color }
        let color = tint == .shade ? LoomTheme.rgb(0, 0.2) : theme.color(ColorRef(tint.value), default: "clear")
        materialTint = (tint.value, themeGeneration, color)
        return color
    }

    func setWindowInactive(_ inactive: Bool) {
        guard inactive != windowInactive else { return }
        windowInactive = inactive
        guard followingMaterials.count > 0 else { return }
        LoomLayerTransaction.still {
            for m in followingMaterials.allObjects { m.setInactive(inactive) }
        }
    }

    func recycleMaterial(_ m: LoomMaterial) {
        followingMaterials.remove(m)
        m.reset()
        materialPool.give(m, m.key)
    }
}

extension LoomView {
    func syncWindowMaterials() {
        renderer.setWindowInactive(window.map {
            LoomMaterialPlan.isInactive(isKey: $0.isKeyWindow, isMain: $0.isMainWindow, appIsActive: LoomApplicationActivity.isActive, canBecomeKey: $0.canBecomeKey)
        } ?? false)
    }
}

extension LoomTheme {
    static var genericRGB: CGColorSpace? { CGColorSpace.loomGenericRGB }

    public static func systemColors(dark: Bool) -> [String: CGColor] {
        LoomSystemColor.resolved(LoomThemeBackendPolicy.systemColors(blue: .blue, teal: .teal, orange: .orange, yellow: .yellow), dark: dark)
    }

    static func brightness(_ c: CGColor, _ amount: CGFloat) -> CGColor? {
        c.loomBrightness { LoomThemeBackendPolicy.brightness($0, amount: amount) }
    }
}

enum VoiceBlobFrame {
    static func scheduleStart(_ flush: @escaping () -> Void) {
        if !LoomFrameCommit.inNextFrame(flush) { DispatchQueue.main.async(execute: flush) }
    }
}
