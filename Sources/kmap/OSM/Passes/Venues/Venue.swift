import Foundation

/// What a map shows of an object: its kinds and its label.
struct Venue {
    /// Their `healthcare` is only a detail of them.
    static let medical: Set = [
        "amenity=hospital", "amenity=clinic", "amenity=doctors", "amenity=dentist", "amenity=pharmacy"
    ]
    /// Those that the rules label by the access, or do not draw.
    static let limited: Set = ["amenity=parking", "amenity=parking_entrance", "amenity=swimming_pool"]

    /// As "amenity=cafe". Of several the first of `VenueWord`, not the first in the file.
    private(set) var tag: String
    private(set) var others: [String]
    /// That of a medical kind, as "healthcare=hospital". Else empty.
    let healthcare: String
    /// What else it is, of the keys that make no venue, as "leisure=playground". Sorted.
    private(set) var features: [String]
    /// The details of the kinds, as "cuisine=pizza".
    private(set) var details: [String]
    let names: VenueNames
    /// It is in the label with the name.
    let brand: String
    /// It is in the label of a place without a name.
    let firm: String
    /// The label where there is nothing else.
    let cuisine: String
    /// The number, as of a hut among others.
    let ref: String
    let access: VenueAccess
    /// In any language.
    let descriptions: [String]

    init(
        tag: String,
        others: [String] = [],
        healthcare: String = "",
        features: [String] = [],
        details: [String] = [],
        names: VenueNames = VenueNames(),
        brand: String = "",
        firm: String = "",
        cuisine: String = "",
        ref: String = "",
        access: VenueAccess = .open,
        descriptions: [String] = []
    ) {
        self.tag = tag
        self.others = others
        self.healthcare = healthcare
        self.features = features
        self.details = details
        self.names = names
        self.brand = brand
        self.firm = firm
        self.cuisine = cuisine
        self.ref = ref
        self.access = access
        self.descriptions = descriptions
    }

    var kinds: [String] { [tag] + others }

    /// Only places of 1 group can cover each other.
    var group: String { Self.medical.contains(tag) || tag.hasPrefix("healthcare=") ? "healthcare" : tag }

    /// Whether a map with this one alone shows all that it shows of the other. 2 names or 2 numbers
    /// are of 2 places, not of 1 mapped twice. Of several kinds a map draws 1, so a place with a
    /// kind more may have another icon.
    func covers(_ other: Venue) -> Bool {
        // Most differ by this alone.
        guard names.covers(other.names) else { return false }
        // A brand that is the name too is shown once.
        let isBranded = [brand, ""].contains(other.brand) || names.has(other.brand)
        let isOfFirm =
            [firm, brand, ""].contains(other.firm) || names.has(other.firm) || !other.names.isEmpty
        // Any other label is more exact than the food.
        let isFed = [cuisine, ""].contains(other.cuisine) || !(names.isEmpty && (brand + firm).isEmpty)
        return isBranded && isOfFirm && isFed && (other.ref.isEmpty || other.ref == ref)
            && (access == other.access || !Self.limited.contains(other.tag))
            && isOfTheKinds(of: other) && features == other.features
            && other.details.allSatisfy(details.contains)
            && tells(descriptionsOf: other)
    }

    /// Nil where no tag is left.
    func without(_ taken: Set<String>) -> Venue? {
        let left = kinds.filter { !taken.contains($0) }
        guard let first = left.first else { return nil }
        var venue = self
        venue.tag = first
        venue.others = Array(left.dropFirst())
        venue.features.removeAll(where: taken.contains)
        venue.details.removeAll(where: taken.contains)
        return venue
    }

    private func isOfTheKinds(of other: Venue) -> Bool {
        if tag == other.tag { return others == other.others }
        return others.isEmpty && other.others.isEmpty && healthcare == other.tag
    }

    /// One that repeats a label is on no map.
    private func tells(descriptionsOf other: Venue) -> Bool {
        if other.descriptions.isEmpty { return true }
        let isNameless = other.names.isEmpty && (other.brand + other.firm).isEmpty
        let kinds = isNameless ? other.kinds.compactMap(KindNames.russian(tag:)) : []
        let shown = RepeatedDescription.shown(
            names: other.names.all + names.all + descriptions,
            kinds: kinds,
            ref: other.ref
        )
        return other.descriptions.allSatisfy { RepeatedDescription.isRepeat($0, of: shown) }
    }
}
