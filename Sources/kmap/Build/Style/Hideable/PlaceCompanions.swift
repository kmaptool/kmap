import Foundation

/// The tags that are a detail of a place, hidden with its own tag.
enum PlaceCompanions {
    /// `yes` is only a mark that a place has one.
    private static let ofAnyPlace = ["shop=yes", "tourism=yes"]
    private static let byTag: [String: [String]] = [
        "amenity=bus_station": ["public_transport=platform"],
        "amenity=fuel": ["shop=convenience"],
        "man_made=water_well": ["amenity=drinking_water", "natural=spring"],
        "tourism=alpine_hut": ["amenity=shelter"],
        "tourism=picnic_site": ["amenity=shelter"],
        "tourism=wilderness_hut": ["amenity=shelter"]
    ]

    static func tags(of tag: String) -> [String] { (byTag[tag] ?? []) + ofAnyPlace.filter { $0 != tag } }
}
