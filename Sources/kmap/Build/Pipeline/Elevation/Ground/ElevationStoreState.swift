import Foundation

struct ElevationStoreState {
    /// Copies of tiles with the heights of OSM summits, ahead of the cache they came from.
    var burned: [DegreeCell: URL] = [:]
    var paths: [URL]?
}
