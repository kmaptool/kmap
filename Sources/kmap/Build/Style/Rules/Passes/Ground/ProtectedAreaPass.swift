import Foundation

/// 1 hatch and 1 outline for national parks, protected areas and reserves.
struct ProtectedAreaPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: conservation areas"
        let rules = """
            \(marker) ---------------------------------------------
            # 1 hatch for all, 0x16. The edge is in `lines`.

            boundary=national_park [0x16 resolution 18]
            boundary=protected_area [0x16 resolution 18]
            leisure=nature_reserve [0x16 resolution 18]
            """

        let added = try files.amend("polygons", unlessMarked: marker) { text in
            text = text.replacingOccurrences(
                of: "leisure=nature_reserve [0x16 resolution 19]",
                with: "leisure=nature_reserve [0x16 resolution 18]"
            )
            RuleText.insertBeforeFinalize(rules, into: &text)
            return true
        }
        guard added else { return }

        // A closed way reaches the line rules too.
        let lineRules = """
            \(marker) ---------------------------------------------
            # 1 outline for all, 0x19.
            # `continue`: a typed line rule would end a closed way before its fill.
            # kmap:zone_edge: a way with 2 of these tags is outlined once.
            # `with_actions`: without it the mark and the name are dropped.

            boundary=national_park & kmap:zone_edge!=* {name '${name}'; set kmap:zone_edge=yes} [0x19 resolution 18 continue with_actions]
            boundary=protected_area & kmap:zone_edge!=* {name '${name}'; set kmap:zone_edge=yes} [0x19 resolution 18 continue with_actions]
            leisure=nature_reserve & kmap:zone_edge!=* {name '${name}'; set kmap:zone_edge=yes} [0x19 resolution 18 continue with_actions]
            """
        try files.insertBeforeFinalize(lineRules, marked: marker, into: "lines")

        log.append("conservation areas added to the rule set")
    }
}
