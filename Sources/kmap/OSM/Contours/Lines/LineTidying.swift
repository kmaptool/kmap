import Foundation

/// The points a line needs. A contour on a line of the grid crosses every edge on it, and a
/// crossing in a node of the grid is on 2 edges: the points in the middle of a straight run and the
/// repeated ones are dropped.
struct LineTidying {
    typealias Point = (lat: Double, lon: Double)

    private(set) var points: [Point] = []
    /// Degrees off the line between its neighbours within which a point is dropped. Of a run of
    /// dropped points the last may be further off.
    private let flatness: Double
    private var last: Point?

    init(flatness: Double, capacity: Int = 0) {
        self.flatness = flatness
        points.reserveCapacity(capacity)
    }

    @inline(__always)
    mutating func add(_ point: Point) {
        if let last, last.lat == point.lat, last.lon == point.lon { return }
        // Back over the whole run, which may be straight throughout.
        while points.count >= 2, isBetween(points[points.count - 2], points[points.count - 1], point) {
            points.removeLast()
        }
        points.append(point)
        last = point
    }

    /// Whether `b` is on the straight line from `a` to `c`, and between them: without the last one
    /// the tip of a spike would go. Not by a cross product of 0, which crossings in floating point
    /// never have.
    @inline(__always)
    private func isBetween(_ a: Point, _ b: Point, _ c: Point) -> Bool {
        let cross = (b.lon - a.lon) * (c.lat - a.lat) - (b.lat - a.lat) * (c.lon - a.lon)
        let span = ((c.lat - a.lat) * (c.lat - a.lat) + (c.lon - a.lon) * (c.lon - a.lon)).squareRoot()
        if span == 0 || abs(cross) / span > flatness { return false }
        let along = (b.lat - a.lat) * (c.lat - a.lat) + (b.lon - a.lon) * (c.lon - a.lon)
        let reach = (b.lat - a.lat) * (b.lat - a.lat) + (b.lon - a.lon) * (b.lon - a.lon)
        return along > 0 && reach <= span * span
    }
}
