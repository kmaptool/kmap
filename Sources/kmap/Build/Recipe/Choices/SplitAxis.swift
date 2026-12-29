import Foundation

enum SplitAxis {
    case longitude, latitude

    /// Kilometres per degree, the longitude at the equator.
    private static let kmPerDegreeLongitude = 111.32, kmPerDegreeLatitude = 110.57

    /// The longer side on the ground, not in degrees.
    static func best(for bbox: BBox) -> SplitAxis {
        guard bbox.isValid else { return .longitude }
        let midLat = (bbox.minLat + bbox.maxLat) / 2
        let lonKm = (bbox.maxLon - bbox.minLon) * kmPerDegreeLongitude * cos(midLat * .pi / 180)
        let latKm = (bbox.maxLat - bbox.minLat) * kmPerDegreeLatitude
        return lonKm >= latKm ? .longitude : .latitude
    }
}
