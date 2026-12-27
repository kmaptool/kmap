import Foundation

/// What an OSM object means: the first of the telling keys that it has.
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
    private static let ranks = Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, $0) })

    static func of(_ tags: [String: String]) -> String? {
        var best = keys.count, meaning: String?
        // An object has fewer tags than there are keys.
        for (key, value) in tags {
            guard let rank = ranks[key], rank < best, !value.isEmpty else { continue }
            (best, meaning) = (rank, value)
        }
        return meaning.map { "\(keys[best])=\($0)" }
    }

    /// Every telling tag, the most telling first.
    static func all(of tags: [String: String]) -> [String] {
        tags.compactMap { key, value in ranks[key].map { (rank: $0, value: value) } }
            .filter { !$0.value.isEmpty }
            .sorted { $0.rank < $1.rank }
            .map { "\(keys[$0.rank])=\($0.value)" }
    }
}
