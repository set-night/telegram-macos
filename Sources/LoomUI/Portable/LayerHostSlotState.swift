import Foundation
import LoomCore

public enum LoomLayerHostPlane {
    case content
    case foreground
    case pointer
}

struct LoomLayerHostSlotState {
    enum Mount: Equatable {
        case content(CGRect)
        case foreground
        case none
    }

    let plane: LoomLayerHostPlane
    let name: String
    private(set) var isShown = false
    private(set) var scale: CGFloat = 0
    private(set) var hostFrame: CGRect?

    init(plane: LoomLayerHostPlane, name: String) {
        self.plane = plane
        self.name = name
    }

    var leadsForeground: Bool { plane == .foreground }
    var sharesScale: Bool { plane != .pointer }
    var scaleForNewHost: CGFloat? { sharesScale && scale > 0 ? scale : nil }

    mutating func setScale(_ value: CGFloat) -> Bool {
        guard scale != value else { return false }
        scale = value
        return true
    }

    mutating func setShown(_ value: Bool) -> Bool {
        guard isShown != value else { return false }
        isShown = value
        return true
    }

    mutating func setHostFrame(_ value: CGRect?) -> Bool {
        guard hostFrame != value else { return false }
        hostFrame = value
        return true
    }

    func mount(in size: CGSize) -> Mount {
        switch plane {
        case .content: return .content(hostFrame ?? CGRect(origin: .zero, size: size))
        case .foreground: return .foreground
        case .pointer: return .none
        }
    }

    func arguments(at point: CGPoint, _ extra: [Value] = [], time: Double? = nil) -> [Value] {
        [.string(name), .double(Double(point.x)), .double(Double(point.y))] + extra + (time.map { [.double($0)] } ?? [])
    }
}
