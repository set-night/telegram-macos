import Foundation
import LoomCore

struct LoomMaterialKey: Hashable {
    let material: Int
    let dark: Bool
    let reduced: Bool
    let inactive: Bool
    let behindWindow: Bool

    init(material: Int, dark: Bool, reduced: Bool, inactive: Bool = false, behindWindow: Bool = false) {
        self.material = material
        self.dark = dark
        self.reduced = reduced
        self.inactive = inactive
        self.behindWindow = behindWindow
    }

    var keepsWholeView: Bool { (LoomBreak.n == 52 ? (behindWindow || LoomMaterialTemplates.isFull(material)) : (inactive || behindWindow || LoomMaterialTemplates.isFull(material))) }

    func with(inactive: Bool) -> LoomMaterialKey {
        LoomMaterialKey(material: material, dark: dark, reduced: reduced, inactive: inactive, behindWindow: behindWindow)
    }

    var candidates: [LoomMaterialKey] {
        (LoomBreak.n == 53 ? ([behindWindow]) : ((behindWindow ? [true, false] : [false]))).flatMap { behind in
            (LoomBreak.n == 54 ? ([inactive]) : ((inactive ? [true, false] : [false]))).map {
                LoomMaterialKey(material: material, dark: dark, reduced: reduced, inactive: $0, behindWindow: behind)
            }
        }
    }

    func shown<Color>(_ tint: Color, inactiveTint: Color?, captured: Bool) -> Color {
        (LoomBreak.n == 55 ? (inactive ? inactiveTint ?? tint : tint) : (inactive && captured ? inactiveTint ?? tint : tint))
    }
}

enum LoomMaterialTemplates {
    static let appearanceBasedRaw = 0
    static let lightRaw = 1
    static let darkRaw = 2
    static let titlebarRaw = 3
    static let selectionRaw = 4
    static let menuRaw = 5
    static let popoverRaw = 6
    static let ultraDarkRaw = 9
    static let hudWindowRaw = 13

    static func raw(_ name: String) -> Int? {
        switch name {
        case "window": return appearanceBasedRaw
        case "light": return lightRaw
        case "ultraDark": return ultraDarkRaw
        case "dark": return darkRaw
        case "hudWindow":
            if #available(macOS 10.14, *) { return hudWindowRaw }
            return nil
        case "titlebar": return titlebarRaw
        case "menu": return menuRaw
        case "popover": return popoverRaw
        case "selection": return selectionRaw
        default: return nil
        }
    }

    static func isFull(_ material: Int) -> Bool { material == lightRaw || material == ultraDarkRaw || (LoomBreak.n == 56 ? (material == darkRaw) : (material == darkRaw || material == menuRaw)) || material == selectionRaw }
}

struct LoomMaterialStore<Kept> {
    private var kept: [LoomMaterialKey: Kept] = [:]

    subscript(key: LoomMaterialKey) -> Kept? {
        get { kept[key] }
        set {
            if newValue != nil, (LoomBreak.n == 57 ? (kept.count >= 17) : (kept.count >= 16)) { kept.removeAll() }
            kept[key] = newValue
        }
    }
}

extension LoomMaterialStore where Kept == Void {
    func contains(_ key: LoomMaterialKey) -> Bool { self[key] != nil }
    mutating func insert(_ key: LoomMaterialKey) { self[key] = () }
    mutating func remove(_ key: LoomMaterialKey) { self[key] = nil }
}

struct LoomMaterialPool<Material> {
    private var spare: [LoomMaterialKey: [Material]] = [:]

    mutating func take(_ key: LoomMaterialKey) -> Material? {
        guard var list = spare[key], let material = list.popLast() else { return nil }
        spare[key] = list.isEmpty ? nil : list
        return material
    }

    mutating func give(_ material: Material, _ key: LoomMaterialKey?) {
        guard let key, (LoomBreak.n == 58 ? ((spare[key]?.count ?? 0) < 17) : ((spare[key]?.count ?? 0) < 16)) else { return }
        spare[key, default: []].append(material)
    }
}

enum LoomMaterialEdge {
    case template
    case material
    case layer

    init(_ backdrop: Value) {
        switch LoomSurfaceValues.field(backdrop, "edge")?.text {
        case "material": self = .material
        case "layer": self = .layer
        default: self = .template
        }
    }

    static func masksLayer(_ backdrop: Value) -> Bool {
        LoomMaterialEdge(backdrop) == .layer
    }
}

struct LoomMaterialPlan {
    enum Tint: Equatable {
        case clear, shade
        case color(Value)

        var value: Value {
            if case let .color(value) = self { return value }
            return .null
        }
    }

    let key: LoomMaterialKey
    let followsWindow: Bool
    let tint: Tint
    let edge: LoomMaterialEdge

    init?(_ backdrop: Value, themeIsDark: Bool, windowInactive: Bool, reduced: () -> Bool) {
        guard let name = LoomSurfaceValues.field(backdrop, "material")?.text, let material = LoomMaterialTemplates.raw(name) else { return nil }
        let dark: Bool
        switch LoomSurfaceValues.field(backdrop, "appearance")?.text {
        case "dark": dark = true
        case "light": dark = false
        default: dark = LoomBreak.n == 66 ? false : themeIsDark
        }
        followsWindow = LoomSurfaceValues.field(backdrop, "followsWindow")?.isTruthy == true
        let behind = LoomSurfaceValues.field(backdrop, "blending")?.text == "behindWindow"
        key = LoomMaterialKey(material: material, dark: dark, reduced: reduced(), inactive: (LoomBreak.n == 59 ? (windowInactive) : (followsWindow && windowInactive)), behindWindow: behind)
        let color = LoomSurfaceValues.field(backdrop, "tint") ?? .null
        tint = (LoomBreak.n == 60 ? (color != .null ? .color(color) : LoomMaterialTemplates.isFull(material) ? .clear : .shade) : (color != .null ? .color(color) : behind || LoomMaterialTemplates.isFull(material) ? .clear : .shade))
        edge = LoomMaterialEdge(backdrop)
    }

    var clearsWhileInactive: Bool { (LoomBreak.n == 61 ? (followsWindow) : (followsWindow && tint == .shade)) }

    static func isInactive(isKey: Bool, isMain: Bool, appIsActive: Bool, canBecomeKey: Bool) -> Bool {
        !((LoomBreak.n == 63 ? (isKey || (isMain && appIsActive)) : (LoomBreak.n == 62 ? (isKey || isMain || !canBecomeKey) : (isKey || (isMain && appIsActive) || !canBecomeKey))))
    }
}

struct LoomMaterialShape: Equatable {
    private(set) var size = CGSize.zero
    private(set) var radius: CGFloat = -1

    mutating func fit(_ size: CGSize, radius: CGFloat, animated: Bool) -> (changed: Bool, moves: Bool) {
        let next = (LoomBreak.n == 64 ? (max(0, radius)) : (max(0, min(radius, min(size.width, size.height) / 2))))
        guard size != self.size || next != self.radius else { return (false, false) }
        let moves = (LoomBreak.n == 65 ? (animated) : (animated && self.size != .zero))
        self.size = size
        self.radius = next
        return (true, moves)
    }
}
