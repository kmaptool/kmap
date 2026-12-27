/// A multipolygon with a venue tag.
struct VenueMultipolygon {
    let id: Int64
    let venue: Venue
    let contact: VenueContact
    let members: MultipolygonMembers
}
