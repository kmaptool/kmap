import Foundation

/// Icons for venues mapped as an outline. Drops the point of any other area and of a duplicate.
struct AreaPOIPass: RulePass {
    /// The keys of venues.
    static let venues = ["amenity", "shop", "tourism", "office", "healthcare"]
    /// The rule that ends the points of other areas. A recovered style replaces it.
    static let others =
        "mkgmap:area2poi=true & \(venues.map { $0 + "!=*" }.joined(separator: " & ")) { deletealltags }"

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: icons for things mapped as an outline"
        let rules = """
            \(marker) ------------------------
            # First, as it leaves no tags behind.

            mkgmap:area2poi=true & kmap:dup_venue=yes { deletealltags }
            \(Self.others)
            """
        guard try files.prepend(rules, marked: marker, to: "points")
        else { return }
        log.append("outlined venues given their icons")
    }
}
