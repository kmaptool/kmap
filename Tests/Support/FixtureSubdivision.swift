import Foundation

/// A detail subdivision: centre and half size in degrees, and its RGN bytes, given or its points'.
struct FixtureSubdivision {
    let lon: Double, lat: Double
    let halfLon: Double, halfLat: Double
    var bytes = 0
    var points: [FixturePoint] = []

    var rgnBytes: Int { points.isEmpty ? bytes : points.reduce(0) { $0 + ($1.sub == nil ? 8 : 9) } }
}
