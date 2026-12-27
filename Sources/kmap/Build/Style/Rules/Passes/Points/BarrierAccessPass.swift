import Foundation

/// Names a barrier, with a note where it cannot be passed.
struct BarrierAccessPass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: barrier access"

        let tags = [
            "gate", "lift_gate", "swing_gate", "kissing_gate", "bollard",
            "block", "cycle_barrier", "stile", "chain", "bus_trap"
        ]
        let locked = words("barrier.locked")
        let noEntry = words("barrier.no-entry")
        let priv = words("barrier.private")

        // `foot` is for walkers, `access` for all that have no tag of their own.
        let states =
            [("locked=yes", locked)]
            + [("no", noEntry), ("private", priv)].map { value, word in
                ("locked!=yes & (foot=\(value) | (foot!=* & access=\(value)))", word)
            }
        var notes: [String] = [], names: [String] = []
        for tag in tags {
            let name = words("barrier.\(tag)")
            notes += states.map { state, word in
                let labels = ["${name}", "\(name) ${ref}", name].map { "'\($0) (\(word))'" }
                return "barrier=\(tag) & \(state) { name \(labels.joined(separator: " | ")) }"
            }
            names.append("barrier=\(tag) { name '${name|def:\(name)}' }")
        }

        // The notes go ahead of inc/name, which labels by a ref or an operator. The names go ahead of
        // the block that draws the barriers and ends them.
        let blocks = [
            (what: "notes", rules: notes, anchor: "include 'inc/name'"),
            (what: "names", rules: names, anchor: BarrierRules.note)
        ]
        for (what, rules, anchor) in blocks {
            switch try files.insert(
                (["\(marker) \(what) ----------------------------------------"] + rules).joined(separator: "\n"),
                marked: "\(marker) \(what)",
                beforeLineWith: anchor,
                into: "points"
            ) {
            case .added:
                log.append("access \(what) of gates and barriers in the language of the map")
            case .missingAnchor:
                log.warn("line \"\(anchor)\" not found in the stock style — access \(what) of barriers left out")
            case .leftAlone:
                break
            }
        }
    }
}
