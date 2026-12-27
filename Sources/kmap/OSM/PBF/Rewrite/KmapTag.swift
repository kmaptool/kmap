import Foundation

/// For the rules of the styles.
enum KmapTag {
    /// The kind of way that a barrier node is on.
    static let barrier = "kmap:on"
    static let repeatedVenue = "kmap:dup_venue"
    /// The house number is of an area that repeats the venue.
    static let movedNumber = "kmap:moved_number"
    static let repair = "kmap:repair"
    static let ferrataEnd = "kmap:ferrata_end"
}
