import LoomCore
import LoomGeometry
@_exported import struct LoomCore.LoomCornerRadii

extension CGMutablePath: LoomPathSink {
    public func pathMove(_ point: CGPoint) { move(to: point) }
    public func pathLine(_ point: CGPoint) { addLine(to: point) }
    public func pathCurve(_ point: CGPoint, control1: CGPoint, control2: CGPoint) { addCurve(to: point, control1: control1, control2: control2) }
    public func pathQuad(_ point: CGPoint, control: CGPoint) { addQuadCurve(to: point, control: control) }
    public func pathClose() { closeSubpath() }
}

public extension LoomPathData {
    public static let parsedPathsLimit = 64
    public static let parsedPathMaxBytes = 4096

    public static func path(_ data: String) -> CGPath? {
        guard data.utf8.count <= parsedPathMaxBytes else { return parsePath(data) }
        parsedPathsLock.lock()
        let cached = parsedPaths[data]
        parsedPathsLock.unlock()
        if let cached { return cached }
        guard let parsed = parsePath(data)?.copy() else { return nil }
        parsedPathsLock.lock()
        if parsedPaths.count >= parsedPathsLimit { parsedPaths.removeAll(keepingCapacity: true) }
        parsedPaths[data] = parsed
        parsedPathsLock.unlock()
        return parsed
    }

    static func parsePath(_ data: String) -> CGPath? {
        let path = CGMutablePath()
        return parse(data, into: path) ? path : nil
    }
}

private let parsedPathsLock = NSLock()
private var parsedPaths: [String: CGPath] = [:]

public struct LoomPathOutline: Equatable {
    let widths: [CGFloat]
    let cap: CGLineCap
    let join: CGLineJoin

    public init(widths: [CGFloat], cap: CGLineCap, join: CGLineJoin) {
        self.widths = widths
        self.cap = cap
        self.join = join
    }

    public func path(around path: CGPath) -> CGPath {
        let combined = CGMutablePath()
        for width in widths { combined.addPath(path.copy(strokingWithWidth: width, lineCap: cap, lineJoin: join, miterLimit: 10)) }
        return combined
    }
}

public extension LoomCornerRadii {
    func path(_ rect: CGRect, inset: CGFloat = 0) -> CGPath {
        let path = CGMutablePath(), shape = outline(rect, inset: inset)
        path.move(to: shape.start)
        for side in shape.sides {
            path.addLine(to: side.end)
            if side.radius > 0 { path.addArc(tangent1End: side.corner, tangent2End: side.next, radius: side.radius) }
        }
        path.closeSubpath()
        return path
    }
}
