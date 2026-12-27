/// The place where 2 segments pass through each other.
enum SegmentCrossing {
    /// Nil where they only touch, and where they are parallel.
    @inline(__always)
    static func place(
        _ a: (lat: Double, lon: Double),
        _ b: (lat: Double, lon: Double),
        _ c: (lat: Double, lon: Double),
        _ d: (lat: Double, lon: Double)
    ) -> (lat: Double, lon: Double)? {
        // From `a`, as the difference of 2 places has all its digits.
        let ab = (lat: b.lat - a.lat, lon: b.lon - a.lon), cd = (lat: d.lat - c.lat, lon: d.lon - c.lon)
        let ac = (lat: c.lat - a.lat, lon: c.lon - a.lon)
        let area = ab.lon * cd.lat - ab.lat * cd.lon
        guard area != 0 else { return nil }
        let along = (ac.lon * cd.lat - ac.lat * cd.lon) / area, alongOther = (ac.lon * ab.lat - ac.lat * ab.lon) / area
        guard along > 0, along < 1, alongOther > 0, alongOther < 1 else { return nil }
        return (a.lat + along * ab.lat, a.lon + along * ab.lon)
    }
}
