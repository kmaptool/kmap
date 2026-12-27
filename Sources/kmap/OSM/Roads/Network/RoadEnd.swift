import Foundation

/// The first or the last point of a way.
struct RoadEnd: Hashable {
    /// By index.
    let way: Int32
    /// False for the first point of the way.
    let atEnd: Bool
}
