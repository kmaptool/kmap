import Foundation

enum RegionQuery {
    case roots
    /// The sub-regions of a region. The id of one without any is searched for.
    case opened(Region)
    case search(String)

    static func of(_ query: String, in index: RegionIndex) -> (kind: RegionQuery, regions: [Region]) {
        let query = query.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { return (.roots, index.children(of: nil)) }
        if let region = index.region(query) ?? index.region(query.lowercased()), region.hasChildren {
            return (.opened(region), index.children(of: region.id))
        }
        return (.search(query), index.search(query, limit: .max))
    }
}
