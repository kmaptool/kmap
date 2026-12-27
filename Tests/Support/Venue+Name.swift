@testable import kmap

extension Venue {
    /// With 1 name, in the language of the place.
    init(
        tag: String,
        others: [String] = [],
        name: String,
        brand: String = "",
        firm: String = "",
        cuisine: String = "",
        ref: String = "",
        access: VenueAccess = .open,
        descriptions: [String] = []
    ) {
        self.init(
            tag: tag,
            others: others,
            names: VenueNames(own: name),
            brand: brand,
            firm: firm,
            cuisine: cuisine,
            ref: ref,
            access: access,
            descriptions: descriptions
        )
    }
}
