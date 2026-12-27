import Foundation

/// Where a new node goes, of a segment of a way.
enum InsertPlace: Comparable {
    /// In front of its first node, to lengthen the way.
    case before
    /// Along the segment, from 0 to 1.
    case at(Double)
}
