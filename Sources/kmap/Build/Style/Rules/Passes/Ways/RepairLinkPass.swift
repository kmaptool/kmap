import Foundation

struct RepairLinkPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: repair links"
        let rule = """
            \(marker) -----------------------------------------------
            # A link the road repair made over a kerb, a bank or a channel. kmap:repair says what it
            # crosses.
            # First, as the link has highway=path too and the stock rule would draw a trail.
            # 0x0d is free in the stock style and a number that routes.
            kmap:repair=* [0x0d road_class=0 road_speed=0 resolution 22]
            """
        guard try files.prepend(rule, marked: marker, to: "lines")
        else { return }

        // A mark with no link under it would warn about nothing. It is on no way, so routes are
        // unchanged.
        try files.prepend(
            """
            \(marker) ---------------------------------------------
            # The mark on a repair link, from the same zoom.
            kmap:repair=* [0x660b resolution 22]
            """,
            marked: marker,
            to: "points"
        )
        log.append("repair links drawn as 0x0d, marked with 0x660b")
    }
}
