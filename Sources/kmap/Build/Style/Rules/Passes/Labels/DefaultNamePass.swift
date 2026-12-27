import Foundation

/// mkgmap's `default_name` labels: in Russian on a Russian map, and set in `<finalize>`. mkgmap sets
/// them after it, where no description can be added.
struct DefaultNamePass: RulePass {
    let cyrillic: Bool

    func apply(to files: RuleFiles, log: Log) throws {
        let words =
            cyrillic
            ? WordList.rows(of: StyleAssets.defaultNameTranslations)
                .map { (old: "default_name '\($0.key)'", new: "default_name '\($0.value)'") } : []
        var translated: Set<String> = []
        for file in RuleFiles.drawing {
            guard let text = files.text(file) else { continue }
            let found = words.filter { text.contains($0.old) }
            _ = try files.replace(found, in: file)
            translated.formUnion(found.map(\.old))
            try files.amend(file, unlessMarked: "# --- kmap: default labels", change: Self.setInFinalize)
        }
        if !translated.isEmpty { log.append("default labels translated: \(translated.count) of \(words.count)") }
    }

    /// Each rule keeps its own, which a sheet quotes.
    private static func setInFinalize(_ text: inout String) -> Bool {
        let rules = TypeRuleReader.rules(in: text).filter { $0.tail.contains("default_name '") }
        guard !rules.isEmpty else { return false }
        var lines = text.components(separatedBy: "\n")
        for rule in rules.reversed() {
            guard let label = rule.tail.allMatches("default_name '[^']*'").first?.dropFirst("default_name ".count)
            else { continue }
            let condition = RuleCondition.withoutActions(rule.condition).trimmingCharacters(in: .whitespaces)
            lines.insert("\(condition) { set kmap:default=\(label) }", at: rule.line)
        }
        text = lines.joined(separator: "\n")
        let block = """
            # --- kmap: default labels ----------------------------------------------
            kmap:default=* { name '${kmap:default}' }
            """
        RuleText.appendToFinalize(block, in: &text)
        return true
    }
}
