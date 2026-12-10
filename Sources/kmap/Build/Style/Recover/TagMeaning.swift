import Foundation

/// What an OSM object means: the first of the telling keys it carries.
enum TagMeaning {
    static let buildingKey = "building"
    static let coastline = "natural=coastline"
    static let noBuilding = "no"
    static let adminLevelKey = "admin_level"
    /// How a relation was assembled, not what it means.
    static let relationTypeKey = "type"

    /// The most telling first, as a source usually has several.
    static let keys: [String] = [
        "highway", "railway", "aerialway", "aeroway", "waterway", "natural", "landuse",
        "leisure", "amenity", "shop", "tourism", "historic", "military", "power",
        "man_made", "barrier", "boundary", "place", "route", "water", "wetland",
        "piste:type", "sport", "office", "craft", "emergency", "healthcare",
        "leaf_type", "public_transport", "ford", "building"
    ]
    static let meaningful = Set(keys)

    static func of(_ tags: [String: String]) -> String? {
        for key in keys {
            if let value = tags[key], !value.isEmpty { return "\(key)=\(value)" }
        }
        return nil
    }
}
