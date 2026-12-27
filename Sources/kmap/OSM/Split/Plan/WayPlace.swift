import Foundation

/// Where a way lies.
enum WayPlace: Equatable {
    /// In no input.
    case absent
    /// Beyond the map, on these sides of it as a whole.
    case beyond(MapSides)
    /// In 1 tile as a whole.
    case tile(UInt16)
    /// The same, with a node in the band of another.
    case near(UInt16)
    /// In several tiles, or partly beyond the map. By the number of a set.
    case set(Int32)
}
