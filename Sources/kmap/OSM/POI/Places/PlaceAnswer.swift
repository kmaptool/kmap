import Foundation

/// What an object is for a file of points of interest.
enum PlaceAnswer {
    case place(PlaceText)
    /// Left out: hidden on the map, or with nothing in its description.
    case hidden, uninformative
    /// No point of interest, or without a description.
    case none
}
