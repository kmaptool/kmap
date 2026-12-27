import Foundation

/// How far a way goes, by its nodes.
enum WayExtent: Equatable {
    case one(UInt16)
    /// 1 tile, with a node in the band of another. Of a ring or a contour that is a span.
    case near(UInt16)
    /// A place in the scan's `spans`.
    case span(Int32)
}
