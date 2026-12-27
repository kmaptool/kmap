import Foundation

struct WayCandidate {
    let slot: Int32
    let aligned: Int
    /// The nodes of the way.
    let length: Int
    /// A closed way the element traces nearly all of: the polygon itself, not a neighbour sharing
    /// an edge.
    let whole: Bool

    /// Whether an element of so many nodes runs along most of the way, or most of it along the way.
    func isTraced(by element: Int) -> Bool { aligned * 2 >= min(length, element) }
}
