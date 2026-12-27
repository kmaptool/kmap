import Foundation

/// What a ring of water is of.
enum WaterRingPart: Sendable, Equatable {
    /// A closed way with the tags of water. One on an island is water too.
    case pond
    /// The multipolygon of this relation.
    case shore(Int64)
    case island(Int64)
    /// One with a part of its shore in another extract. It is closed straight.
    case cutIsland(Int64)
}
