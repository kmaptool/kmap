/// An area that repeats a venue.
struct RepeatedVenue: Equatable {
    /// The places on its ground that show all of it.
    var within: Set<VenueKeeper> = []
    /// The smallest area around it that does.
    var around: VenueID?
    /// Its own, which the places that stay may lack.
    let contact: VenueContact

    var keepers: Set<VenueKeeper> { around.map { within.union([.area($0)]) } ?? within }
}
