import Foundation

/// Icons for venues mapped as an outline. Drops the point of any other area and of a duplicate.
struct AreaPOIPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: icons for things mapped as an outline"
        let rules = """
            \(marker) ------------------------
            # First, as it leaves no tags behind.

            mkgmap:area2poi=true & kmap:dup_venue=yes { deletealltags }
            mkgmap:area2poi=true & amenity!=* & shop!=* & tourism!=* & office!=* \
            & healthcare!=* { deletealltags }
            """
        guard try files.prepend(rules, marked: marker, to: "points")
        else { return }
        log.append("outlined venues given their icons")
    }
}
