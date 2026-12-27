import Foundation

/// An extract in the index of Geofabrik.
struct Region {
    let id: String
    let name: String
    let parentID: String?
    let pbfURL: URL?
    /// Around all of the region.
    let bbox: BBox
    /// A box per ring of the outline, so a region across 180 deg has 2 distant boxes, not 1 round
    /// the globe. For counting ground, as elevation cells.
    let boxes: [BBox]
    /// The outline, a ring of [lon, lat] per entry of `boxes`.
    var rings: [[(lon: Double, lat: Double)]] = []
    var childIDs: [String] = []

    var hasChildren: Bool { !childIDs.isEmpty }

    /// About how many DEM tiles of 1 x 1 deg the region has.
    var demTileCount: Int { boxes.reduce(0) { $0 + $1.demTileCount } }

    /// The path of the region, for the names of files.
    var slug: String { id }

    var md5URL: URL? { pbfURL.flatMap(ExtractLocator.checksum) }

    /// Even-odd over all the rings, so an enclave is left out. A region without an outline goes by
    /// its boxes.
    func holds(lat: Double, lon: Double) -> Bool {
        guard !rings.isEmpty else {
            return boxes.isEmpty
                ? bbox.contains(lat: lat, lon: lon) : boxes.contains { $0.contains(lat: lat, lon: lon) }
        }
        var inside = false
        for at in rings.indices where rings[at].count >= 3 {
            if at < boxes.count, !boxes[at].contains(lat: lat, lon: lon) { continue }
            if Self.ring(rings[at], holds: lat, lon) { inside.toggle() }
        }
        return inside
    }

    /// Whether the whole box is inside the outline or outside it. Nil where the outline crosses the
    /// box, or may.
    func holdsWhole(_ box: BBox) -> Bool? {
        guard !rings.isEmpty else { return nil }
        for at in rings.indices where rings[at].count >= 3 {
            if at < boxes.count, !boxes[at].intersects(box) { continue }
            let ring = rings[at]
            var j = ring.count - 1
            for i in 0..<ring.count {
                let a = ring[i], b = ring[j]
                if max(a.lon, b.lon) >= box.minLon, min(a.lon, b.lon) <= box.maxLon,
                    max(a.lat, b.lat) >= box.minLat, min(a.lat, b.lat) <= box.maxLat
                {
                    return nil
                }
                j = i
            }
        }
        return holds(lat: (box.minLat + box.maxLat) / 2, lon: (box.minLon + box.maxLon) / 2)
    }

    private static func ring(_ ring: [(lon: Double, lat: Double)], holds lat: Double, _ lon: Double) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in 0..<ring.count {
            let a = ring[i], b = ring[j]
            if (a.lat > lat) != (b.lat > lat),
                lon < (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat) + a.lon
            {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// Whether the point is on the ring itself, where ray casting is undecided.
    private static func ring(_ ring: [(lon: Double, lat: Double)], passes lat: Double, _ lon: Double) -> Bool {
        var j = ring.count - 1
        for i in 0..<ring.count {
            let a = ring[i], b = ring[j]
            if (b.lon - a.lon) * (lat - a.lat) == (b.lat - a.lat) * (lon - a.lon),
                lat >= min(a.lat, b.lat), lat <= max(a.lat, b.lat), lon >= min(a.lon, b.lon), lon <= max(a.lon, b.lon)
            {
                return true
            }
            j = i
        }
        return false
    }

    /// Rings of an outline do not cross, so 1 point of `ring` off `other` is enough: a vertex, or
    /// else the middle of a side.
    private static func ring(_ ring: [(lon: Double, lat: Double)], isInside other: [(lon: Double, lat: Double)]) -> Bool
    {
        if let off = ring.first(where: { !Self.ring(other, passes: $0.lat, $0.lon) }) {
            return Self.ring(other, holds: off.lat, off.lon)
        }
        var j = ring.count - 1
        for i in 0..<ring.count {
            let middle = (lon: (ring[i].lon + ring[j].lon) / 2, lat: (ring[i].lat + ring[j].lat) / 2)
            if !Self.ring(other, passes: middle.lat, middle.lon) {
                return Self.ring(other, holds: middle.lat, middle.lon)
            }
            j = i
        }
        return false
    }

    /// The ground of the outline without its enclaves, on an equal-area projection. Only for
    /// comparing regions.
    var outlineArea: Double {
        func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
        guard !rings.isEmpty else {
            return (boxes.isEmpty ? [bbox] : boxes).reduce(0.0) {
                $0 + ($1.isValid ? ($1.maxLon - $1.minLon) * (sine($1.maxLat) - sine($1.minLat)) : 0)
            }
        }
        var area = 0.0
        for (at, ring) in rings.enumerated() where ring.count >= 3 {
            var twice = 0.0
            var j = ring.count - 1
            for i in 0..<ring.count {
                twice += (ring[i].lon - ring[j].lon) * (sine(ring[i].lat) + sine(ring[j].lat))
                j = i
            }
            let around = rings.indices.filter {
                $0 != at && rings[$0].count >= 3 && Self.ring(ring, isInside: rings[$0])
            }
            area += around.count.isMultiple(of: 2) ? abs(twice) / 2 : -abs(twice) / 2
        }
        return area
    }
}
