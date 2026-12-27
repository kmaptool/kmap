/// What the tags of a venue are made of.
enum VenueWord: Comparable {
    // The kinds, the one that counts first.
    case amenity, shop, tourism, office, healthcare
    /// A kind that makes no venue, as a castle, but is drawn too.
    case feature
    /// A kind of the food, or the label of a place without a name.
    case cuisine
    case name, russianName, englishName, brand, `operator`, ref, description, access
    // Values.
    case customers, permit, closed, no
}
