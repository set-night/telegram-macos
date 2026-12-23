import LoomCore
import LoomGeometry

class LoomReorderDrag {
    enum Step { case ignored, lift, follow }
    enum Release { case discarded, landing, drop }

    weak var forEach: Element?
    weak var group: Element?
    weak var container: Element?
    weak var clip: Element?
    let from: Int
    var hole: Int
    var order: [Int]?
    var range: ClosedRange<Int>
    var down: CGPoint
    let rowTop: CGFloat
    let rowBottom: CGFloat
    let horizontal: Bool
    let grid: Bool
    let lazy: Bool
    let hold: Bool
    var pointer: CGPoint = .zero
    var slots: [CGRect] = []
    var active = false
    var followed = false
    var landing = false
    var sliding = false
    var startOrigin: CGPoint?

    init(forEach: Element, group: Element, container: Element, from: Int, down: CGPoint, rowTop: CGFloat, rowBottom: CGFloat, horizontal: Bool, hold: Bool, grid: Bool = false, lazy: Bool = false) {
        self.grid = grid
        self.lazy = lazy
        self.forEach = forEach
        self.group = group
        self.container = container
        self.from = from
        self.hole = from
        self.range = from...from
        self.down = down
        self.rowTop = rowTop
        self.rowBottom = rowBottom
        self.horizontal = horizontal
        self.hold = hold
    }

    var moved: Bool { hole != from }
    var fillsGap: Bool { !hold && !horizontal }
    var springsToPointer: Bool { !followed && !grid && !(horizontal && hold) }

    func drag(to p: CGPoint) -> Step {
        guard !landing else { return .ignored }
        guard !active else { return .follow }
        if hold {
            pointer = p
            return .ignored
        }
        if grid { return hypot(p.x - down.x, p.y - down.y) > 4 ? .lift : .ignored }
        let main = horizontal ? p.x : p.y
        return main < rowTop || main >= rowBottom ? .lift : .ignored
    }

    func holdStill() -> Bool {
        guard abs(pointer.x - down.x) <= 2, abs(pointer.y - down.y) <= 2 else { return false }
        down = pointer
        return true
    }

    func release() -> Release {
        landing ? .landing : active ? .drop : .discarded
    }

    func plateOrigin(from position: CGPoint, pointer p: CGPoint, contentStart: CGFloat?) -> CGPoint? {
        var target = position
        if grid {
            guard let start = startOrigin else { return nil }
            target = CGPoint(x: (start.x + p.x - down.x).rounded(), y: (start.y + p.y - down.y).rounded())
        } else if horizontal {
            target.x = max(contentStart ?? -.infinity, (rowTop + p.x - down.x).rounded())
        } else {
            target.y = max(contentStart ?? 0, (rowTop + p.y - down.y).rounded())
        }
        return target == position ? nil : target
    }

    func scrollStep(_ p: CGPoint, in frame: CGRect) -> CGFloat {
        let main = horizontal ? p.x : p.y
        let low = horizontal ? frame.minX : frame.minY, high = horizontal ? frame.maxX : frame.maxY
        return main < low ? main - low : main > high ? main - high : 0
    }

    func reachableHole(_ index: Int, isMovable: (Int) -> Bool) -> Int {
        let wanted = min(max(index, range.lowerBound), range.upperBound)
        guard lazy else { return wanted }
        let step = wanted < hole ? -1 : 1
        var reached = hole
        while reached != wanted, isMovable(reached + step) { reached += step }
        return reached
    }

    static func liftShape(card: CGRect, corner: CGFloat, slot: CGRect) -> (rect: CGRect, radius: CGFloat) {
        let card = card.offsetBy(dx: -slot.minX, dy: -slot.minY)
        let radius = min(corner, card.width / 2, card.height / 2)
        let plain = card.minX <= 0 && card.maxX >= slot.width && card.minY <= -radius && card.maxY >= slot.height + radius
        return (plain ? .zero : card, radius)
    }
}

struct LoomReorderMove: Equatable {
    let offset: Int
    let key: String
    let fallback: String

    static func available(at index: Int, in range: ClosedRange<Int>, horizontal: Bool) -> [LoomReorderMove] {
        var moves: [LoomReorderMove] = []
        if index > range.lowerBound {
            moves.append(horizontal ? LoomReorderMove(offset: -1, key: "VoiceOver.Common.MoveEarlier", fallback: "Move Earlier")
                : LoomReorderMove(offset: -1, key: "VoiceOver.Common.MoveUp", fallback: "Move Up"))
        }
        if index < range.upperBound {
            moves.append(horizontal ? LoomReorderMove(offset: 1, key: "VoiceOver.Common.MoveLater", fallback: "Move Later")
                : LoomReorderMove(offset: 1, key: "VoiceOver.Common.MoveDown", fallback: "Move Down"))
        }
        return moves
    }

    func title(_ localized: String) -> String { localized == key ? fallback : localized }
}

extension Element {
    func reorderScroll(horizontal: Bool) -> Element? {
        var node: Element? = self
        while let current = node {
            if current.kind == (horizontal ? .hscroll : .scroll) { return current }
            node = current.parent
        }
        return nil
    }

    var roundedClip: Element? {
        var node: Element? = self
        while let current = node {
            if current.style.clip && current.style.cornerRadius > 0 { return current }
            node = current.parent
        }
        return nil
    }
}
