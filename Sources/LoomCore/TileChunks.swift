import Foundation
import LoomGame
import LoomGeometry

public struct LoomTileChunks: Equatable {
    public let columns: Int
    public let rows: Int
    private let width: CGFloat
    private let height: CGFloat

    public init(_ map: LoomTilemap, scale: Float, side: Int) {
        columns = (map.width + side - 1) / side
        rows = (map.height + side - 1) / side
        width = CGFloat(Float(side * map.tileWidth) * scale)
        height = CGFloat(Float(side * map.tileHeight) * scale)
    }

    public func frame(_ column: Int, _ row: Int) -> CGRect {
        CGRect(x: CGFloat(column) * width, y: CGFloat(row) * height, width: width, height: height)
    }

    public func range(visible: CGRect, origin: CGPoint) -> SIMD4<Int32>? {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return nil }
        let area = visible.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -width * 0.5, dy: -height * 0.5)
        guard area.minX.isFinite, area.maxX.isFinite, area.minY.isFinite, area.maxY.isFinite else { return nil }
        func first(_ edge: CGFloat, _ count: Int) -> Int32 { Int32(min(CGFloat(count), max(0, edge.rounded(.down)))) }
        func last(_ edge: CGFloat, _ count: Int) -> Int32 { Int32(max(-1, min(CGFloat(count - 1), edge.rounded(.down)))) }
        return SIMD4(first(area.minX / width, columns), first(area.minY / height, rows), last(area.maxX / width, columns), last(area.maxY / height, rows))
    }

    public static func oldest(_ lastSeen: [Int: Int], _ count: Int) -> [Int] {
        lastSeen.sorted { $0.value < $1.value }.prefix(max(0, count)).map(\.key)
    }
}

public extension LoomSpriteSheet {
    func automaticClip(controller: String?, walks: Bool, animator: LoomSpriteAnimator) -> Int? {
        let mode = controller ?? (walks ? "walk" : clipIndex("walk") == animator.clip ? "idle" : nil)
        guard let mode, let next = clipIndex(mode), next != animator.clip else { return nil }
        let loops = clips.indices.contains(animator.clip) ? clips[animator.clip].loop : true
        return loops || animator.finished ? next : nil
    }

    func part(frame: Int32, width: Int, height: Int) -> CGRect? {
        let part = sourceRect(frame: frame)
        guard part.x >= 0, part.y >= 0, part.width > 0, part.height > 0, part.width <= width, part.height <= height,
              part.x <= width - part.width, part.y <= height - part.height else { return nil }
        let across = CGFloat(width), down = CGFloat(height)
        return CGRect(x: CGFloat(part.x) / across, y: CGFloat(part.y) / down, width: CGFloat(part.width) / across, height: CGFloat(part.height) / down)
    }
}

public extension LoomPlatformerInput {
    init(held keys: Set<String>) {
        let left = keys.contains("left") || keys.contains("a"), right = keys.contains("right") || keys.contains("d")
        self.init(move: (right ? 1 : 0) - (left ? 1 : 0), jump: keys.contains("space") || keys.contains("up") || keys.contains("w"),
                  down: keys.contains("down") || keys.contains("s"))
    }

    func joined(with other: LoomPlatformerInput) -> LoomPlatformerInput {
        LoomPlatformerInput(move: max(-1, min(1, move + other.move)), jump: jump || other.jump, down: down || other.down)
    }
}
