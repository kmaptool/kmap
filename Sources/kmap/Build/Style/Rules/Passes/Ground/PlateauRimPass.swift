import Foundation

/// The rim of a named plateau. The members of a multipolygon are marked from `relations`.
struct PlateauRimPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: plateau rim"

        let memberRules = """
            \(marker) ---------------------------------------------
            # The members of a multipolygon have no tags, so they are marked for the rule in `lines`.

            (type=multipolygon | type=boundary) & natural=fell & name=*
            { apply { set kmap:fell_edge=yes } }
            """
        try files.append(memberRules, marked: marker, to: "relations")

        let rules = """
            \(marker) ---------------------------------------------
            # A receiver draws the higher number last, so a reserve edge, 0x19, covers the rim.

            # `continue`, or the rim would end the way before its fill. Named plateaus only: an
            # unnamed fell is often a patch of meadow.
            (kmap:fell_edge=yes | (natural=fell & name=*)) & highway!=* {name '${name}'} [0x12 resolution 21 continue with_actions]
            """
        guard try files.insertBeforeFinalize(rules, marked: marker, into: "lines")
        else { return }
        log.append("plateau rim outline added to the rule set")
    }
}
