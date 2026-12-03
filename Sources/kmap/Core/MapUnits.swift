import Foundation

/// Garmin map units: 24 bits to the full circle, and the grid tiles are aligned to.
enum MapUnits {
    static let circle = Int32(1 << 24), halfCircle = Int32(1 << 23)
    /// 24 bits hold -180 deg but not +180, and the DEM rounds edges out by 4 units.
    static let eastmostEdge = halfCircle - 4

    static let grain: Int32 = 2048
    /// The same grain as a shift and a mask.
    static let gridShift: Int32 = 11, gridMask = grain - 1

    private static let unitsPerCircle = Double(1 << 24), degreesPerCircle = 360.0
    private static let edge = Double(1 << 23)

    /// Rounds as Java's Math.round does. Clamped, as a corrupt coordinate must not trap.
    static func of(_ degrees: Double) -> Int32 {
        let units = (degrees * unitsPerCircle / degreesPerCircle + 0.5).rounded(.down)
        if !(units < edge) { return Int32(edge) }
        if units <= -edge { return -Int32(edge) }
        return Int32(units)
    }

    static func degrees(_ units: Int32) -> Double {
        Double(units) * degreesPerCircle / unitsPerCircle
    }

    /// A longitude as seen from `centre`, continued past 180 deg.
    static func nearSide(_ lon: Int32, of centre: Int32) -> Int32 {
        if lon - centre > halfCircle { return lon - circle }
        if centre - lon > halfCircle { return lon + circle }
        return lon
    }

    /// The same in degrees.
    static func nearSide(_ lon: Double, of centre: Double) -> Double {
        if lon - centre > 180 { return lon - 360 }
        if centre - lon > 180 { return lon + 360 }
        return lon
    }

    /// As the header of an extract across 180 deg does.
    static func spansEveryLongitude(minLon: Double, maxLon: Double) -> Bool {
        maxLon - minLon >= degreesPerCircle
    }
}
