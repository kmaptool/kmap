import Foundation

/// What a map shows of an object: its kinds and its label.
struct Venue {
    /// mkgmap makes a POI of an area with one of the kinds.
    static let words = KnownWords<VenueWord>([
        ("amenity", .amenity), ("shop", .shop), ("tourism", .tourism), ("office", .office),
        ("healthcare", .healthcare), ("barrier", .feature), ("leisure", .feature), ("highway", .feature),
        ("railway", .feature), ("natural", .feature), ("man_made", .feature), ("historic", .feature),
        ("emergency", .feature), ("military", .feature), ("power", .feature), ("aeroway", .feature),
        ("waterway", .feature), ("craft", .feature), ("internet_access", .feature), ("shelter_type", .feature),
        ("fee", .feature), ("country", .feature), ("landuse", .feature), ("sport", .feature),
        ("climbing", .feature), ("public_transport", .feature), ("aerialway", .feature), ("water", .feature),
        ("ford", .feature), ("mountain_pass", .feature), ("place", .feature), ("landmark", .feature),
        ("cuisine", .cuisine), ("name", .name), ("name:ru", .russianName),
        ("name:en", .englishName), ("brand", .brand), ("operator", .operator), ("ref", .ref),
        ("description", .description), ("description:ru", .description), ("description:en", .description),
        ("access", .access), ("customers", .customers), ("permit", .permit), ("private", .closed), ("no", .no)
    ])

    /// Their `healthcare` is only a detail of them.
    static let medical: Set = [
        "amenity=hospital", "amenity=clinic", "amenity=doctors", "amenity=dentist", "amenity=pharmacy"
    ]
    /// Those that the rules label by the access, or do not draw.
    static let limited: Set = ["amenity=parking", "amenity=parking_entrance", "amenity=swimming_pool"]
    /// Those with another icon or label beside a tag of this key, whatever its value.
    static let refined = [
        "tourism=attraction": "historic", "amenity=shelter": "shelter_type", "amenity=parking": "fee",
        "amenity=embassy": "country"
    ]
    /// Those with the same icon whatever the cuisine. Any other may have that of the food too.
    static let unrefinedByCuisine: Set = [
        "amenity=cafe", "amenity=fast_food", "amenity=pub", "amenity=biergarten", "amenity=food_court"
    ]
    /// The tags that make a point of their own and are not among those that can be hidden.
    static let unhideable: Set = [
        "leisure=bowling_alley", "leisure=swimming_pool", "sport=9pin", "sport=10pin", "sport=multi",
        "sport=skating", "sport=skiing", "sport=swimming", "sport=climbing", "climbing=crag", "climbing=area",
        "climbing=boulder", "climbing=yes", "climbing=route", "climbing=route_bottom", "railway=platform",
        "public_transport=platform", "aerialway=station", "natural=saddle", "natural=wood", "landuse=wood",
        "landuse=forest", "water=lake", "water=pond", "ford=yes", "ford=stream", "ford=stepping_stones",
        "mountain_pass=yes", "place=city", "place=town", "place=village", "place=suburb", "place=hamlet",
        "place=island", "place=islet", "place=locality", "place=isolated_dwelling"
    ]
    /// The keys that make a point beside that of any kind.
    static let additional: Set = ["internet_access"]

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

    /// Nil for what is no venue. The texts are read only for a venue.
    @inline(__always)
    init?(
        _ block: OSMBlock,
        words: BlockWords<VenueWord>,
        count: Int,
        _ pair: (Int) -> (key: Int32, value: Int32)
    ) {
        var first: (kind: VenueWord, at: Int)?
        // Few have more than 1 kind.
        var more: [(kind: VenueWord, at: Int)] = []
        var name: Int32?, russian: Int32?, english: Int32?, brand: Int32?, firm: Int32?, cuisine: Int32?, ref: Int32?
        var descriptions: [Int32] = [], access = VenueAccess.open, hasFeatures = false
        for at in 0..<count {
            let pair = pair(at)
            guard let word = words[pair.key] else { continue }
            switch word {
            case .feature: hasFeatures = true
            case .cuisine:
                cuisine = pair.value
                hasFeatures = true
            case .name: name = pair.value
            case .russianName: russian = pair.value
            case .englishName: english = pair.value
            case .brand: brand = pair.value
            case .operator: firm = pair.value
            case .ref: ref = pair.value
            case .description: descriptions.append(pair.value)
            case .access: access = VenueAccess(words[pair.value])
            case .customers, .permit, .closed, .no: break
            case .amenity, .shop, .tourism, .office, .healthcare:
                guard words[pair.value] != .no else { break }
                // Of a key with 2 values the last one counts.
                if let found = first, found.kind != word {
                    more.removeAll { $0.kind == word }
                    more.append(word < found.kind ? found : (word, at))
                    if word < found.kind { first = (word, at) }
                } else {
                    first = (word, at)
                }
            }
        }
        guard let first else { return nil }
        func text(_ at: Int) -> String {
            let (key, value) = pair(at)
            return block.text(Int(key)) + "=" + block.text(Int(value))
        }
        func value(_ at: Int32?) -> String { at.map { block.text(Int($0)) } ?? "" }
        let tag = text(first.at)
        var healthcare = ""
        if let at = more.firstIndex(where: { $0.kind == .healthcare }), Self.medical.contains(tag) {
            healthcare = text(more.remove(at: at).at)
        }
        let others = more.isEmpty ? [] : more.sorted { $0.kind < $1.kind }.map { text($0.at) }
        // Read here only: roads and rivers have them too.
        let further =
            hasFeatures
            ? (0..<count).filter { at in
                let word = words[pair(at).key]
                return (word == .feature || word == .cuisine) && words[pair(at).value] != .no
            }
            .map(text) : []
        let details = further.isEmpty ? [] : Self.details(of: [tag] + others, among: further)
        self.init(
            tag: tag,
            others: others,
            healthcare: healthcare,
            features: further.filter { tag in
                (HideableFeatures.tags.contains(tag) || Self.unhideable.contains(tag)) && !details.contains(tag)
            }.sorted(),
            details: details,
            names: VenueNames(own: value(name), russian: value(russian), english: value(english)),
            brand: value(brand),
            firm: value(firm),
            cuisine: value(cuisine),
            ref: value(ref),
            access: access,
            descriptions: descriptions.map(value).filter { !$0.isEmpty }
        )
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

    private static func details(of kinds: [String], among tags: [String]) -> [String] {
        var keys = additional.union(kinds.compactMap { refined[$0] })
        if unrefinedByCuisine.isDisjoint(with: kinds) { keys.insert("cuisine") }
        return tags.filter { tag in keys.contains { tag.hasPrefix($0 + "=") } }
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
