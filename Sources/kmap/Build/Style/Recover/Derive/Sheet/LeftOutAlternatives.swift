/// Of the alternatives of a rule, those that their map leaves out: a rule above it takes them, at a
/// zoom that nothing is drawn at.
struct LeftOutAlternatives {
    let rules: DefaultRuleBook
    let undrawn: UndrawnRules

    func added(to sheet: [String]) -> [String] {
        var sheet = SheetEntries(sheet)
        for kind in ElementKind.allCases {
            for line in rules.allLines(forKind: DefaultRuleBook.file(for: kind)) {
                guard
                    let span = RuleNarrowing.leadingGroup(of: line.text)?.span
                        ?? RuleNarrowing.wildcardHead(of: line.text), let number = line.number
                else { continue }
                let pairs = undrawn.leftOut(of: line, kind), left = pairs.compactMap(RuleCondition.quoted)
                guard !left.isEmpty, !undrawn.contains(line, kind) else { continue }
                guard let entry = sheet.made(for: line) else { continue }
                let rule = line.replacementSplitting(group: left, span: span, to: number)
                // One that goes on leaves them to the rule, and so does one for lines the closed ways.
                if line.goesOn || kind == .line { sheet.narrow(from: entry, without: pairs) }
                guard !line.goesOn || line.keepsActions else { continue }
                sheet.insert(SheetRuleText.hidden(rule, of: line, kind), at: entry)
            }
        }
        return sheet.rows
    }
}
