import Foundation

/// A point of a subdivision: its type's first byte, and its offset from the centre in map units.
struct FixturePoint {
    let type: Int
    var sub: Int?
    var dLon = 0
    var dLat = 0
}
