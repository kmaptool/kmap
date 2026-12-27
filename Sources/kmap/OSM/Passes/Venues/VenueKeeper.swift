/// The place for which an area goes.
enum VenueKeeper: Hashable {
    /// It never goes itself.
    case node(Int64)
    case area(VenueID)
}
