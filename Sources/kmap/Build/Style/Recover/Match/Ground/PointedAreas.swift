/// Which areas of a sort have a point inside.
enum PointedAreas: Equatable {
    case all
    case none
    /// Those with the tag, whatever its value.
    case having(String)
    case lacking(String)
}
