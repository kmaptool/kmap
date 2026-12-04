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
            if found > 0 {
                done.append(feature.name)
            } else {
                log.warn("could not hide \(feature.name) — the rule has changed in this mkgmap")
            }
        }
        if !done.isEmpty { log.append("hidden: \(done.joined(separator: ", "))") }
    }
}
