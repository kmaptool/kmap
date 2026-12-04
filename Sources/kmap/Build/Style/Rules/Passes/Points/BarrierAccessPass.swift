import Foundation

/// Names a barrier and says when it cannot be passed.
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

        var lines = [
            "\(marker) ----------------------------------------------",
            "# Action-only: the barrier still falls through to the type rules below.",
            ""
        ]
        for tag in tags {
            let base = "${name|def:\(words("barrier.\(tag)"))}"
            lines.append("barrier=\(tag) & locked=yes { name '\(base) (\(locked))' }")
            lines.append(
                "barrier=\(tag) & locked!=yes & access=no"
                    + " { name '\(base) (\(noEntry))' }"
            )
            lines.append(
                "barrier=\(tag) & locked!=yes & access!=no & foot=no"
                    + " { name '\(base) (\(noEntry))' }"
            )
            lines.append(
                "barrier=\(tag) & locked!=yes & access=private & foot!=yes"
                    + " { name '\(base) (\(priv))' }"
            )
            lines.append("barrier=\(tag) { name '\(base)' }")
        }

        // Ahead of the block that draws them, which ends the barrier.
        switch try files.insert(
            lines.joined(separator: "\n"),
            marked: marker,
            beforeLineWith: BarrierRules.note,
            into: "points"
        ) {
        case .added:
            log.append("barriers named in the map's language, with access noted")
        case .missingAnchor:
            log.warn("the barrier block was not found — barrier access left unlabelled")
        case .leftAlone:
            break
        }
    }
}
