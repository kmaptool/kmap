import Foundation

/// Ahead of `inc/name`, whose `ref` rule would name the pass first.
struct PassCategoryPass: RulePass {
    let words: StyleWords

    /// A `ref` goes where `inc/name` would put it.
    var rules: String {
        let condition = "(mountain_pass=yes | natural=saddle) & rtsa_scale ~ '\(PassCategory.pattern)'"
        let label = PassCategory.label(words), pass = words("terrain.pass")
        return "\(condition) & name=* & !(name ~ '\(PassCategory.inName)')"
            + " { name '${ref} ${name} (\(label))' | '${name} (\(label))' }\n"
            + "\(condition) & name!=* { name '\(pass) ${ref} \(label)' | '\(pass) \(label)' }"
    }

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: pass categories"
        switch try files.insert(
            marker + " --------------------------------------------\n" + rules,
            marked: marker,
            beforeLineWith: "include 'inc/name'",
            into: "points"
        ) {
        case .added: log.append("mountain passes labelled with their category")
        case .missingAnchor: log.warn("inc/name is not included here - passes left without their category")
        case .leftAlone: break
        }
    }
}
