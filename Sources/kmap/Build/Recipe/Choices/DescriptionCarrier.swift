/// The field for the OSM `description`. All but `inName` are fields of an address, which only a POI
/// has, and are shown when it is opened.
enum DescriptionCarrier: String, CaseIterable {
    case off
    /// The text may get into the address search.
    case street
    /// Not in the search. A device shows it as a phone number, and some firmware hides it.
    case phone
    /// The address search by region stops working.
    case region
    case postcode
    /// In brackets after the name, for any object with a name.
    case inName

    var label: String {
        switch self {
        case .off: return t("off")
        case .street: return t("as address line")
        case .phone: return t("as phone line (kept out of search)")
        case .region: return t("as region line (what OpenTopoMap uses)")
        case .postcode: return t("as postcode line")
        case .inName: return t("after the name in brackets — also drawn on the map")
        }
    }

    /// The address tag for the text. Nil for none.
    var tag: String? {
        switch self {
        case .off, .inName: return nil
        case .street: return "mkgmap:street"
        case .phone: return "mkgmap:phone"
        case .region: return "mkgmap:region"
        case .postcode: return "mkgmap:postal_code"
        }
    }
}
