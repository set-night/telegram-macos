import Foundation

public struct LoomSwitchDrag {
    public static let travel: CGFloat = 14

    public let start: CGPoint
    public private(set) var isDragged: Bool
    public private(set) var isOn: Bool
    public private(set) var offset: CGFloat = 0
    private let initial: Bool

    public init(isOn: Bool, at start: CGPoint, isDragged: Bool = false) {
        (self.isOn, self.start, self.isDragged) = (isOn, start, isDragged)
        initial = isOn
    }

    public mutating func move(to p: CGPoint, mirrored: Bool = false, unit: CGFloat) {
        let dx = (p.x - start.x) * (mirrored ? -1 : 1)
        isDragged = isDragged || hypot(dx, p.y - start.y) >= 3
        guard isDragged else { return }
        let travel = max(Self.travel * unit, 0.001), position = (initial ? 1 : 0) + dx / travel
        isOn = position == 0.5 ? initial : position > 0.5
        let displacement = (position - (isOn ? 1 : 0)) * travel, limit = 3 * unit
        offset = limit > 0 ? displacement / (abs(displacement) + limit) * limit : 0
    }
}
