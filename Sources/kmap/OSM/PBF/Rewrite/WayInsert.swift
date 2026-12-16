import Foundation

struct WayInsert {
    /// The node that starts the segment.
    let anchor: Int64
    /// Which place of the anchor in the way, from 0: a way may pass through a node twice.
    let occurrence: Int
    /// Along the segment, from 0 to 1. Negative is in front of the anchor.
    let along: Double
    let node: Int64
}
