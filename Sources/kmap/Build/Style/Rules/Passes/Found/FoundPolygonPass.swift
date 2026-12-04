import Foundation

struct FoundPolygonPass: RulePass {
    static let marker = "# --- kmap: drawn nowhere until now (polygons)"

    static let rules = """
        \(marker) ----------------------
        # After the stock rules, which answer first.

        # 0x25 is the pedestrian area, 0x0e the runway.
        railway=platform [0x25 resolution 23]
        aeroway=apron [0x0e resolution 21]

        # 0x0c is the industrial estate, 0x05 the car park.
        landuse=landfill [0x0c resolution 20]
        highway=service & (area=yes | mkgmap:mp_created=true) [0x05 resolution 23]

        # 0x4f is the scrub.
        natural=heath [0x4f resolution 21]
        """

    /// Each goes ahead of the stock rule for every value of its key.
    static let aheadOfEvery: [(key: String, marker: String, rules: String)] = [
        (
            "man_made", "# --- kmap: drawn nowhere until now (man-made areas)",
            """
            # 0x25 is the pedestrian area.
            man_made=pier [0x25 resolution 22]
            man_made=breakwater [0x25 resolution 22]
            """
        ),
        (
            "tourism", "# --- kmap: drawn nowhere until now (tourism areas)",
            """
            # 0x17 is the park.
            tourism=picnic_site [0x17 resolution 23]
            """
        )
    ]

    func apply(to files: RuleFiles, log: Log) throws {
        var added = try files.insertBeforeFinalize(
            Self.rules,
            marked: Self.marker,
            into: "polygons"
        )
        for block in Self.aheadOfEvery {
            let went = try files.insert(
                block.marker + " ---\n" + block.rules,
                marked: block.marker,
                aheadOfEvery: block.key,
                into: "polygons"
            )
            added = added || went
        }
        guard added else { return }
        log.append("aprons, platforms, piers and 5 other polygon kinds added to the rule set")
    }
}
