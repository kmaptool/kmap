/// A ring of the outline of a region, in degrees. The first point may be repeated at the end.
struct RegionRing {
    typealias Point = (lon: Double, lat: Double)

    let points: [Point]

    init(_ points: [Point]) { self.points = points }

    /// On an equal-area projection. Only to compare.
    var area: Double {
        var twice = 0.0
        eachSide { twice += ($0.lon - $1.lon) * (EqualArea.sine($0.lat) + EqualArea.sine($1.lat)) }
        return abs(twice) / 2
    }

    /// By casting a ray. Undecided for a point on the ring.
    func holds(lat: Double, lon: Double) -> Bool {
        var inside = false
        eachSide { a, b in
            if (a.lat > lat) != (b.lat > lat), lon < (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat) + a.lon {
                inside.toggle()
            }
        }
        return inside
    }

    /// Whether a side may cross the box: the box of the side meets it.
    func mayCross(_ box: BBox) -> Bool {
        hasSide { a, b in
            max(a.lon, b.lon) >= box.minLon && min(a.lon, b.lon) <= box.maxLon
                && max(a.lat, b.lat) >= box.minLat && min(a.lat, b.lat) <= box.maxLat
        }
    }

    /// Rings of an outline do not cross, so 1 point off the other ring is enough: a vertex, or else
    /// the middle of a side.
    func isInside(_ other: RegionRing) -> Bool {
        if let off = points.first(where: { !other.passes(lat: $0.lat, lon: $0.lon) }) {
            return other.holds(lat: off.lat, lon: off.lon)
        }
        var off: Point?
        _ = hasSide { a, b in
            let middle = (lon: (a.lon + b.lon) / 2, lat: (a.lat + b.lat) / 2)
            if !other.passes(lat: middle.lat, lon: middle.lon) { off = middle }
            return off != nil
        }
        return off.map { other.holds(lat: $0.lat, lon: $0.lon) } ?? false
    }

    private func passes(lat: Double, lon: Double) -> Bool {
        hasSide { a, b in
            (b.lon - a.lon) * (lat - a.lat) == (b.lat - a.lat) * (lon - a.lon)
                && lat >= min(a.lat, b.lat) && lat <= max(a.lat, b.lat)
                && lon >= min(a.lon, b.lon) && lon <= max(a.lon, b.lon)
        }
    }

    @inline(__always)
    private func eachSide(_ body: (Point, Point) -> Void) {
        _ = hasSide {
            body($0, $1)
            return false
        }
    }

    /// Each point with the one before it, the first with the last.
    @inline(__always)
    private func hasSide(where isWanted: (Point, Point) -> Bool) -> Bool {
        var before = points.count - 1
        for at in points.indices {
            if isWanted(points[at], points[before]) { return true }
            before = at
        }
        return false
    }
}
