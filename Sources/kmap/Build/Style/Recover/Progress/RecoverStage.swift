import Foundation

enum RecoverStage: Equatable {
    case preparing
    /// Walking the map's tiles: no total until done, so a count, not a bar.
    case reading
    case indexing(String)
    /// Matching map elements against that ground, with a true total.
    case matching(String)
    /// What geometry could not name, asked of the place: unmatched points, coarse fills over their
    /// ways.
    case placing(String)
    case deriving
}
