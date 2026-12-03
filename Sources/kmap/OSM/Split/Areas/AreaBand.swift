import Foundation

/// The areas of a node in a neighbour's shape band.
struct AreaBand: Hashable {
    let strict: AreaHits
    /// Those a shape through it goes to.
    let shape: AreaHits
}
