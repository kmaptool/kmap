import Foundation

struct OutlineRing {
    typealias Point = (lon: Double, lat: Double)

    /// Fewer are a line.
    static let fewestPoints = 3
    private static let turn = 360.0, longitudes = -180.0...180.0

    /// Whether the ring adds ground or is a hole in it.
    var isHole = false
    var points: [Point]

    var box: BBox {
        points.reduce(into: BBox.empty) { $0.extend(lon: $1.lon, lat: $1.lat) }
    }

    /// The parts of a ring that runs past 180 deg, each with the longitudes of its side.
    func sides() -> [OutlineRing] {
        if points.allSatisfy({ Self.longitudes.contains($0.lon) }) { return [self] }
        return [-Self.turn, 0, Self.turn].compactMap { shift in
            let moved = points.map { (lon: $0.lon + shift, lat: $0.lat) }
            let west = Self.cut(moved, at: Self.longitudes.lowerBound) { $0 >= $1 }
            let part = Self.cut(west, at: Self.longitudes.upperBound) { $0 <= $1 }
            let ring = OutlineRing(isHole: isHole, points: part), box = ring.box
            // One that ends at 180 deg has a line on the other side.
            return part.count >= Self.fewestPoints && box.minLon < box.maxLon ? ring : nil
        }
    }

    /// Whether the rectangle has ground of the ring: a point of the ring is in it, a corner of it
    /// is in the ring, or their edges cross, as a long border may cut a corner of it.
    func touches(_ rect: BBox) -> Bool {
        if points.contains(where: { rect.contains(lat: $0.lat, lon: $0.lon) }) { return true }
        let corners: [Point] = [
            (rect.minLon, rect.minLat), (rect.maxLon, rect.minLat),
            (rect.maxLon, rect.maxLat), (rect.minLon, rect.maxLat)
        ]
        if corners.contains(where: contains) { return true }
        return Self.edges(points).contains { a, b in
            Self.edges(corners).contains { c, d in Self.cross(a, b, c, d) }
        }
    }

    /// By ray casting.
    func contains(_ point: Point) -> Bool {
        var isInside = false
        for (b, a) in Self.edges(points) where (a.lat > point.lat) != (b.lat > point.lat) {
            if point.lon < (b.lon - a.lon) * (point.lat - a.lat) / (b.lat - a.lat) + a.lon { isInside.toggle() }
        }
        return isInside
    }

    /// The part of a ring on 1 side of a meridian.
    private static func cut(_ points: [Point], at edge: Double, keeps: (Double, Double) -> Bool) -> [Point] {
        var part: [Point] = []
        for (a, b) in edges(points) {
            if keeps(a.lon, edge) != keeps(b.lon, edge) {
                part.append((edge, a.lat + (b.lat - a.lat) * (edge - a.lon) / (b.lon - a.lon)))
            }
            if keeps(b.lon, edge) { part.append(b) }
        }
        return part
    }

    /// Each point with the one before it, the first with the last.
    private static func edges(_ points: [Point]) -> some Sequence<(Point, Point)> {
        points.indices.lazy.map { (points[$0 == 0 ? points.count - 1 : $0 - 1], points[$0]) }
    }

    private static func cross(_ a: Point, _ b: Point, _ c: Point, _ d: Point) -> Bool {
        func side(_ p: Point, _ q: Point, _ r: Point) -> Double {
            (q.lon - p.lon) * (r.lat - p.lat) - (q.lat - p.lat) * (r.lon - p.lon)
        }
        return side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0
    }
}
