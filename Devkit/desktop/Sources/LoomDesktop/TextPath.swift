import CLoomHost
import Foundation
import LoomCore

final class TextPathRun {
    private var spec: LoomTextPathSpec?
    private var travelled: CGFloat = 0
    private var last = 0.0
    private var moving = false

    func advance(_ next: LoomTextPathSpec, active: Bool, reducesMotion: Bool, late lag: Double = 0, at now: Double) -> (distance: CGFloat, moving: Bool) {
        if next != spec || reducesMotion {
            travelled = 0
        } else if moving {
            travelled += CGFloat(max(0, now - last)) * next.speed
        }
        spec = next
        last = now
        moving = active && !reducesMotion && next.speed > 0
        return (max(0, travelled - CGFloat(lag) * next.speed), moving)
    }
}

#if !os(Android)
extension TextBlock {
    var pathClusters: [LoomTextPathCluster] {
        var lineStart = 0.0
        return (0..<lines).flatMap { line -> [LoomTextPathCluster] in
            let start = CGFloat(lineStart), clusters = (0..<loom_text_turned_clusters(id, UInt32(line))).map { loom_text_turned_cluster(id, UInt32(line), $0) }
            lineStart += clusters.map { Double($0.x + $0.width) }.max() ?? widths[line]
            return clusters.map { LoomTextPathCluster(line: line, location: Int($0.start), x: CGFloat($0.x), advance: CGFloat($0.width), lineStart: start) }
        }
    }
}
#endif

extension Painter {
    static let mostPathClusters = 2000

    func alongPath(_ spec: LoomTextPathSpec, _ look: Look, _ block: TextBlock, tint: Ink?, _ c: Canvas, _ size: CGSize, _ visible: Area) -> Bool {
        #if os(Android)
        return false
        #else
        let clusters = block.pathClusters, path = LoomRoundedRectPath(rect: spec.rect ?? CGRect(origin: .zero, size: size), radius: spec.radius)
        guard clusters.count <= Self.mostPathClusters else { return false }
        let run = look.pathRun.advance(spec, active: active, reducesMotion: reducesMotion || path.length <= 0, late: lag, at: time)
        let distances = LoomTextPathCluster.distances(clusters, tracking: spec.tracking)
        let lineBox = Double(block.size.height) / Double(max(1, block.lines)), ink = (tint ?? .clear).packed
        var index: UInt32 = 0, line = 0
        for (cluster, distance) in zip(clusters, distances) {
            if cluster.line != line { (index, line) = (0, cluster.line) }
            defer { index += 1 }
            let drop = spec.centered ? block.baselines[line] - (Double(line) + 0.5) * lineBox : 0
            for copy in 0..<spec.copies {
                let at = path.point(at: spec.distance(distance, copy: copy, travelled: run.distance, length: path.length), inset: spec.inset)
                let t = Affine.translation(0, drop).then(.rotation(Double(at.angle))).then(.translation(Double(at.point.x), Double(at.point.y))).then(c.t)
                loom_text_turned_paint(block.id, UInt32(line), index, Float(t.a), Float(t.b), Float(t.c), Float(t.d), Float(t.tx), Float(t.ty), Float(c.alpha), tint != nil, ink)
            }
        }
        if run.moving, c.t.area(path.rect).touches(visible, within: lineBox * c.t.magnitude) { again(1.0 / 60) }
        return true
        #endif
    }
}
