import Foundation

/// Distances on the ground over a flat earth: enough for the metres between 2 lines.
enum GroundMetres {
    static let perDegree = 111_320.0

    static func perLonDegree(at lat: Double) -> Double {
        perDegree * cos(lat * .pi / 180)
    }

    /// The distance between 2 near points in metres, on a plane.
    /// - Parameter kx: `perLonDegree` near them.
    static func distance(_ alat: Double, _ alon: Double, _ blat: Double, _ blon: Double, _ kx: Double) -> Double {
        let dx = (blon - alon) * kx, dy = (blat - alat) * perDegree
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The distance from a point to a segment in metres, and where along it the point lands, 0 to
    /// 1.
    /// - Parameter kx: `perLonDegree` at the point.
    static func project(
        _ plat: Double,
        _ plon: Double,
        _ alat: Double,
        _ alon: Double,
        _ blat: Double,
        _ blon: Double,
        _ kx: Double
    ) -> (Double, Double) {
        let ax = (alon - plon) * kx, ay = (alat - plat) * perDegree
        let bx = (blon - plon) * kx, by = (blat - plat) * perDegree
        let dx = bx - ax, dy = by - ay
        if dx == 0 && dy == 0 { return ((ax * ax + ay * ay).squareRoot(), 0) }
        let t = max(0, min(1, -(ax * dx + ay * dy) / (dx * dx + dy * dy)))
        let ox = ax + t * dx, oy = ay + t * dy
        return ((ox * ox + oy * oy).squareRoot(), t)
    }
}
