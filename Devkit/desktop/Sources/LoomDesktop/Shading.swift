import Foundation

final class Shading {
    private let stops: [(at: Double, ink: Ink)]
    private let across: (x: Double, y: Double)
    private let middle: Double
    private let span: Double

    init?(from start: Spot, to end: Spot, _ stops: [(at: Double, ink: Ink)], on t: Affine) {
        let way = end - start, size = t.a * t.d - t.b * t.c, length = Contour.dot(way, way)
        guard length > 0, abs(size) > 1e-12 else { return nil }
        let own = Spot(t.d * way.x - t.b * way.y, t.a * way.y - t.c * way.x) / (size * length), steepness = Contour.length(own)
        self.stops = stops
        across = (own.x / steepness, own.y / steepness)
        span = 1 / steepness
        middle = Contour.dot(t.at(start), own) / steepness + span / 2
    }

    func gradient(over box: Area, alpha: Double) -> Gradient? {
        let reach = abs(across.x) * box.width + abs(across.y) * box.height
        guard reach > 0, reach.isFinite else { return nil }
        let centre = (box.left + box.right) / 2 * across.x + (box.top + box.bottom) / 2 * across.y
        return Gradient(stops: stops.map { ((middle + ($0.at - 0.5) * span - centre) / reach + 0.5, $0.ink.faded(alpha)) },
                        angle: atan2(across.y, across.x) * 180 / .pi + 90)
    }
}
