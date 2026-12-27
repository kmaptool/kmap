import Foundation

/// A ring of a shore.
struct WaterRing: Sendable {
    /// Latitude and longitude in turn. As Float they are within a metre, and a cell of the
    /// mask is 15 m.
    var points: [Float]
    var part: WaterRingPart

    var count: Int { points.count / 2 }

    /// With the longitudes of a ring across 180 deg continued past it: from a point to the next is
    /// less than half a turn.
    var continued: WaterRing {
        guard (1..<max(1, count)).contains(where: { abs(lon($0) - lon($0 - 1)) > 180 }) else { return self }
        var ring = self
        for i in 1..<count {
            ring.points[2 * i + 1] = Float(MapUnits.nearSide(ring.lon(i), of: ring.lon(i - 1)))
        }
        return ring
    }

    /// In degrees, for comparing rings of 1 lake.
    var area: Double {
        guard count > 0 else { return 0 }
        let (y, x) = (lat(0), lon(0))
        let doubled = (1..<count).reduce(0.0) { sum, i in
            sum + (lon(i - 1) - x) * (lat(i) - y) - (lon(i) - x) * (lat(i - 1) - y)
        }
        return abs(doubled) / 2
    }

    var box: BBox { (0..<count).reduce(into: .empty) { $0.extend(lon: lon($1), lat: lat($1)) } }

    func moved(east degrees: Int) -> WaterRing {
        guard degrees != 0 else { return self }
        var ring = self
        for i in 0..<count { ring.points[2 * i + 1] += Float(degrees) }
        return ring
    }

    /// Even-odd, for a ring without a jump at 180 deg.
    func contains(lat: Double, lon: Double) -> Bool {
        var isIn = false
        for i in 0..<count {
            let j = i == 0 ? count - 1 : i - 1
            guard (self.lat(i) > lat) != (self.lat(j) > lat) else { continue }
            let share = (lat - self.lat(i)) / (self.lat(j) - self.lat(i))
            if lon < self.lon(i) + share * (self.lon(j) - self.lon(i)) { isIn.toggle() }
        }
        return isIn
    }

    /// Whether every point of another ring is one of this. 2 islands may have a point in common.
    func hasPoints(of other: WaterRing) -> Bool {
        let own = Dictionary(grouping: 0..<count, by: lat)
        return (0..<other.count).allSatisfy { i in
            (own[other.lat(i)] ?? []).contains { MapUnits.nearSide(lon($0), of: other.lon(i)) == other.lon(i) }
        }
    }

    func lat(_ i: Int) -> Double { Double(points[2 * i]) }
    func lon(_ i: Int) -> Double { Double(points[2 * i + 1]) }
}
