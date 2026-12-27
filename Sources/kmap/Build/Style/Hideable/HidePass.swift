import Foundation

struct HidePass: RulePass {
    let hidden: Set<String>

    func apply(to files: RuleFiles, log: Log) throws {
        var done: [String] = []
        for id in hidden.sorted() {
            guard let feature = HideableFeatures.feature(id: id) else {
                log.warn("could not hide \(id) — there is no such feature")
                continue
            }
            var found = 0
            for rule in feature.substitutions { found += try files.replace([(rule.old, rule.new)], in: rule.file) }
            for tag in feature.tags { try files.amend("points") { Self.removeNotes(on: tag, from: &$0) } }
            if found > 0 {
                done.append(feature.name)
            } else {
                log.warn("could not hide \(feature.name) — the rule has changed in this mkgmap")
            }
        }
        if !done.isEmpty { log.append("hidden: \(done.joined(separator: ", "))") }
    }

    /// The rules that only name a kind: the first label stays, and would name what is drawn there
    /// instead.
    private static func removeNotes(on tag: String, from text: inout String) -> Bool {
        let lines = text.components(separatedBy: "\n")
        let kept = lines.filter { line in
            guard line.hasPrefix("\(tag) & "), line.hasSuffix("' }"), let open = line.firstIndex(of: "{") else {
                return true
            }
            return !line[open...].hasPrefix("{ name '")
        }
        guard kept.count < lines.count else { return false }
        text = kept.joined(separator: "\n")
        return true
    }
}
