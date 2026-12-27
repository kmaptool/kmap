import Foundation

/// The cells for a source, as they are before its download.
struct DEMTileShare {
    /// Not in the cache.
    var unconverted: [DegreeCell] = []
    /// Of those, already downloaded.
    var kept: [DegreeCell] = []
    /// Of those, not downloaded.
    var missing: [DegreeCell] = []
    /// Of those, the ones to download.
    var asked: [DegreeCell] = []
    /// Whether the source gave its list of cells.
    var listed = false

    /// Missing cells that the source does not have.
    var unpublished: [DegreeCell] {
        let asked = Set(asked)
        return missing.filter { !asked.contains($0) }
    }
}
