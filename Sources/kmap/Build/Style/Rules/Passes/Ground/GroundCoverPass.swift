import Foundation

struct GroundCoverPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: ground cover"
        let rules = """
            \(marker) ------------------------------------------------

            # From the zoom of the forest, scrub and sand. natural=fell has no fill: its rim is in
            # `lines`, and the hatch of a reserve is what shows inside.
            natural=grassland [0x55 resolution 18]
            # An outlined boulder; the nodes are in `points`.
            natural=bare_rock | natural=rock & area=yes | natural=stone [0x56 resolution 18]
            natural=scree | natural=shingle [0x54 resolution 18]
            """
        guard try files.insertBeforeFinalize(rules, marked: marker, into: "polygons")
        else { return }

        // 0x6614 is a point type, and mkgmap refuses a style with it in `polygons`.
        let pointRules = """
            \(marker) ------------------------------------------------
            # A lone boulder has the icon of natural=rock.

            natural=stone [0x6614 resolution 24]
            """
        try files.insertBeforeFinalize(pointRules, marked: marker, into: "points")

        log.append("grassland, bare rock and scree given ground cover")
    }
}
