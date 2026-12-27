import Foundation

/// What the rewriter tags a node with.
struct BarrierTags {
    /// The kind of the way each barrier is on, by node. The style language has no ways of a node.
    var kinds: [Int64: BarrierWayKind] = [:]
    var ferratas = FerrataEndsTally()
}
