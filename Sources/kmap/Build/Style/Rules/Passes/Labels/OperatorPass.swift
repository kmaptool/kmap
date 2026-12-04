import Foundation

/// Keeps the operator out of a label that has a name.
struct OperatorPass: RulePass {
    private static let anchor = "brand=${name}     { delete brand; }"

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# kmap: an object with a name of its own does not need its operator too"
        var changed = false
        let added = try files.amend("inc/name", unlessMarked: marker) { text in
            let rule = Self.anchor + "\n\n" + marker + "\nname=* { delete operator; }"
            changed = RuleText.replace([(Self.anchor, rule)], in: &text) == 0
            return !changed
        }
        if added { log.append("operator dropped from labels that already carry a name") }
        if changed { log.warn("inc/name has changed in this mkgmap — operator left in labels") }
    }
}
