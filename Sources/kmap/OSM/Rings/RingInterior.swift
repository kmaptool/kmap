import Foundation

/// A point inside a ring, for the POI of an area.
enum RingInterior {
    typealias Place = (lat: Double, lon: Double)

    /// 2 times the square degrees below which a ring is a line.
    private static let flat = 1e-18

    /// In square degrees, for either direction.
    static func area(_ ring: [Place]) -> Double {
        guard ring.count >= 3 else { return 0 }
        let ring = whole(ring, near: ring[0].lon)
        var twice = 0.0
        for i in 0..<ring.count {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            twice += a.lon * b.lat - b.lon * a.lat
        }
        return abs(twice) / 2
    }

    /// The centroid, or where it is outside, as for a crescent, the middle of the widest stretch
    /// inside on its latitude, or on that of the middle. The centre of the box of a line.
    static func point(_ ring: [Place], holes: [[Place]] = []) -> Place? {
        guard let first = ring.first else { return nil }
        let holes = holes.map { whole($0, near: first.lon) }
        return pointOfWhole(whole(ring, near: first.lon), holes: holes).map {
            ($0.lat, $0.lon > 180 ? $0.lon - 360 : $0.lon < -180 ? $0.lon + 360 : $0.lon)
        }
    }

    /// The ring with its longitudes going on past 180 deg, where it is across it.
    private static func whole(_ ring: [Place], near lon: Double) -> [Place] {
        ring.map { ($0.lat, $0.lon - lon > 180 ? $0.lon - 360 : $0.lon - lon < -180 ? $0.lon + 360 : $0.lon) }
    }

    private static func pointOfWhole(_ ring: [Place], holes: [[Place]]) -> Place? {
        guard let south = ring.map(\.lat).min(), let north = ring.map(\.lat).max(),
            let west = ring.map(\.lon).min(), let east = ring.map(\.lon).max()
        else { return nil }
        let box = ((south + north) / 2, (west + east) / 2)
        let centroid = centroid(ring)
        for lat in [centroid?.lat, box.0].compactMap({ $0 }) {
            let stretches = stretches(at: lat, of: ring, without: holes)
            if let centroid, lat == centroid.lat,
                stretches.contains(where: { $0.from <= centroid.lon && centroid.lon <= $0.to })
            {
                return centroid
            }
            if let widest = stretches.max(by: { $0.to - $0.from < $1.to - $1.from }) {
                return (lat, (widest.from + widest.to) / 2)
            }
        }
        return box
    }

    /// Nil for a line. From the first point: in degrees from 0 the area of a house is lost in the
    /// rounding.
    private static func centroid(_ ring: [Place]) -> Place? {
        guard ring.count >= 3 else { return nil }
        let origin = ring[0]
        var twice = 0.0, cLat = 0.0, cLon = 0.0
        for i in 1..<(ring.count - 1) {
            let a = (lat: ring[i].lat - origin.lat, lon: ring[i].lon - origin.lon)
            let b = (lat: ring[i + 1].lat - origin.lat, lon: ring[i + 1].lon - origin.lon)
            let cross = a.lon * b.lat - b.lon * a.lat
            twice += cross
            cLon += (a.lon + b.lon) * cross
            cLat += (a.lat + b.lat) * cross
        }
        guard abs(twice) > flat else { return nil }
        return (origin.lat + cLat / (3 * twice), origin.lon + cLon / (3 * twice))
    }

    /// The stretches of a latitude in the ring and in no hole, from west to east.
    private static func stretches(
        at lat: Double,
        of ring: [Place],
        without holes: [[Place]]
    ) -> [(from: Double, to: Double)] {
        // A hole may be of another outer ring, outside this one.
        var crossings: [(lon: Double, isOfHole: Bool)] = []
        for (number, edges) in ([ring] + holes).enumerated() {
            for i in 0..<edges.count {
                let a = edges[i], b = edges[(i + 1) % edges.count]
                if (a.lat > lat) == (b.lat > lat) { continue }
                crossings.append((a.lon + (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat), number > 0))
            }
        }
        crossings.sort { $0.lon < $1.lon }
        var found: [(from: Double, to: Double)] = []
        var isInRing = false, isInHole = false
        for (here, next) in zip(crossings, crossings.dropFirst()) {
            if here.isOfHole { isInHole.toggle() } else { isInRing.toggle() }
            if isInRing, !isInHole { found.append((here.lon, next.lon)) }
        }
        return found
    }
}
