import Foundation

/// A geographic bounding box in degrees.
struct BBox: Codable, Equatable {
    var minLon: Double
    var minLat: Double
    var maxLon: Double
    var maxLat: Double

    static let empty = BBox(
        minLon: .infinity,
        minLat: .infinity,
        maxLon: -.infinity,
        maxLat: -.infinity
    )

    var isValid: Bool { minLon <= maxLon && minLat <= maxLat && minLon.isFinite && maxLat.isFinite }

    mutating func extend(lon: Double, lat: Double) {
        minLon = Swift.min(minLon, lon)
        maxLon = Swift.max(maxLon, lon)
        minLat = Swift.min(minLat, lat)
        maxLat = Swift.max(maxLat, lat)
    }

    /// Edge by edge, so an empty or a damaged box moves no other edge.
    func union(_ other: BBox) -> BBox {
        BBox(
            minLon: Swift.min(minLon, other.minLon),
            minLat: Swift.min(minLat, other.minLat),
            maxLon: Swift.max(maxLon, other.maxLon),
            maxLat: Swift.max(maxLat, other.maxLat)
        )
    }

    /// Grown by `margin` and snapped to whole degrees, the size of a DEM tile.
    func snappedOutward(margin: Double = 0.0) -> BBox {
        BBox(
            minLon: (minLon - margin).rounded(.down),
            minLat: (minLat - margin).rounded(.down),
            maxLon: (maxLon + margin).rounded(.up),
            maxLat: (maxLat + margin).rounded(.up)
        )
    }

    var display: String {
        guard isValid else { return "—" }
        return "\(corners.southWest)  →  \(corners.northEast)"
    }

    var corners: (southWest: String, northEast: String) {
        (
            "\(Fmt.coord(minLat, lat: true)) \(Fmt.coord(minLon, lat: false))",
            "\(Fmt.coord(maxLat, lat: true)) \(Fmt.coord(maxLon, lat: false))"
        )
    }

    func contains(lat: Double, lon: Double) -> Bool {
        lon >= minLon && lon <= maxLon && lat >= minLat && lat <= maxLat
    }

    func contains(_ other: BBox) -> Bool {
        other.minLon >= minLon && other.maxLon <= maxLon
            && other.minLat >= minLat && other.maxLat <= maxLat
    }

    func intersects(_ other: BBox) -> Bool {
        minLon <= other.maxLon && maxLon >= other.minLon
            && minLat <= other.maxLat && maxLat >= other.minLat
    }

    /// Not a ground area: comparable only between boxes.
    var squareDegrees: Double {
        guard isValid else { return 0 }
        return (maxLon - minLon) * (maxLat - minLat)
    }

    /// `.empty` where the boxes miss each other.
    func intersection(_ other: BBox) -> BBox {
        let box = BBox(
            minLon: Swift.max(minLon, other.minLon),
            minLat: Swift.max(minLat, other.minLat),
            maxLon: Swift.min(maxLon, other.maxLon),
            maxLat: Swift.min(maxLat, other.maxLat)
        )
        return box.isValid ? box : .empty
    }

    /// The ground in both, on each side of 180 deg. Empty where they miss.
    func shared(with other: BBox) -> [BBox] {
        sidesOf180.flatMap { side in other.sidesOf180.map { side.intersection($0) } }.filter(\.isValid)
    }

    /// Within -180...180: 1 box, or 2 where it crosses 180 deg.
    var sidesOf180: [BBox] {
        guard isValid, maxLon - minLon < 360 else { return [self] }
        // Turned until the west edge is within -180..<180.
        let turn = ((minLon + 180) / 360).rounded(.down) * 360
        let box = BBox(minLon: minLon - turn, minLat: minLat, maxLon: maxLon - turn, maxLat: maxLat)
        guard box.maxLon > 180 else { return [box] }
        return [
            BBox(minLon: box.minLon, minLat: minLat, maxLon: 180, maxLat: maxLat),
            BBox(minLon: -180, minLat: minLat, maxLon: box.maxLon - 360, maxLat: maxLat)
        ]
    }

    /// Moved by whole turns to where its middle is the nearest to `lon`.
    func turned(toward lon: Double) -> BBox {
        let turn = ((lon - (minLon + maxLon) / 2) / 360).rounded() * 360
        return BBox(minLon: minLon + turn, minLat: minLat, maxLon: maxLon + turn, maxLat: maxLat)
    }

    /// Degrees to the nearest edge, 0 inside. Longitude is not scaled by latitude, so the value is
    /// comparable only with another such distance.
    func distance(toLat lat: Double, lon: Double) -> Double {
        let dx = Swift.max(0, Swift.max(minLon - lon, lon - maxLon))
        let dy = Swift.max(0, Swift.max(minLat - lat, lat - maxLat))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// DEM tiles of 1 deg x 1 deg, a proxy for the cost of contours.
    var demTileCount: Int {
        guard isValid else { return 0 }
        let s = snappedOutward()
        return max(0, Int(s.maxLon - s.minLon)) * max(0, Int(s.maxLat - s.minLat))
    }
}
