import Foundation

struct WayCandidate {
    let slot: Int32
    let aligned: Int
    /// A closed way the element traces nearly all of: the polygon itself, not a neighbour sharing
    /// an edge.
    let whole: Bool
}
