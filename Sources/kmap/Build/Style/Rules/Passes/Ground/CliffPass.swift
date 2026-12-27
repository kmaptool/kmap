import Foundation

struct CliffPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: cliffs"
        let rules = """
            \(marker) ------------------------------------------------------
            # No stock rule draws natural=cliff as a line.

            # `continue`, so the area that ends at it is still drawn.
            natural=cliff {name '${name}'} [0x2b resolution 22 continue]
            natural=arete | natural=ridge {name '${name}'} [0x2b resolution 22]
            # Not man_made=embankment nor barrier=retaining_wall: there are as many as cliffs.
            """
        guard try files.insertBeforeFinalize(rules, marked: marker, into: "lines")
        else { return }
        log.append("cliffs added to the rule set")
    }
}
