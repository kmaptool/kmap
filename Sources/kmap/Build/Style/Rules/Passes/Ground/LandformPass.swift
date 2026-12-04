import Foundation

struct LandformPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: landforms"
        let rules = """
            \(marker) ---------------------------------------------
            # 0x23 and 0x24 are not numbers a receiver routes on: a track often runs along a
            # cutline, as 1 way with both tags.

            man_made=cutline [0x23 resolution 21]
            natural=valley & name=* { name '${name}' } [0x24 resolution 20]
            """

        guard try files.insertBeforeFinalize(rules, marked: marker, into: "lines")
        else { return }
        log.append("valleys and cutlines added to the rule set")
    }
}
