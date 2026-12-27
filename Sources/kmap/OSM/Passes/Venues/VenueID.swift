/// Ways and relations have ids of their own.
enum VenueID: Hashable, Comparable {
    case way(Int64), relation(Int64)
}
