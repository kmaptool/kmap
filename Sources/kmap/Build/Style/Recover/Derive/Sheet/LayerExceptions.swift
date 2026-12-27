/// Of the objects that a layer of ours lies over, though other rules draw them, those that their map
/// draws without the layer: a shop has its own number there, not that of a building too.
struct LayerExceptions {
    let rules: DefaultRuleBook
    let readings: [String: CodeReading]

    func added(to sheet: [String]) -> [String] {
        var sheet = SheetEntries(sheet)
        for kind in ElementKind.allCases {
            for line in rules.allLines(forKind: DefaultRuleBook.file(for: kind)) where line.goesOn && !line.isRoad {
                let without = kinds(of: line, kind, without: sheet.numbers(of: line))
                    .compactMap(RuleCondition.without)
                guard !without.isEmpty, let entry = sheet.made(for: line) else { continue }
                sheet.narrow(from: entry, by: without)
            }
        }
        return sheet.rows
    }

    /// The kinds that are drawn without the numbers.
    private func kinds(of line: DefaultRuleLine, _ kind: ElementKind, without numbers: Set<Int>) -> [String] {
        // Few rules are layers: the others are not looked for among all the objects.
        let layered = objects(of: line, kind, where: numbers.contains)
        guard layered.values.contains(where: { $0.count >= DeriveThresholds.fewestWitnesses }) else { return [] }
        let otherwise = objects(of: line, kind) { !numbers.contains($0) }
        return KindExceptions.kinds(drawn: layered, otherwise: otherwise)
    }

    /// Those of the codes that the rule lies over, by the tag that a rule of another thing draws them by.
    private func objects(
        of line: DefaultRuleLine,
        _ kind: ElementKind,
        where isWanted: (Int) -> Bool
    ) -> [String: Set<Int64>] {
        let own = Set(line.meanings.map(DeriveKeys.key(of:)))
        var objects: [String: Set<Int64>] = [:]
        for reading in readings.values where reading.code.kind == kind && isWanted(reading.code.type) {
            for meaning in reading.buckets.values {
                let tags = Set(meaning.tags.keys.filter { !own.contains(DeriveKeys.key(of: $0)) })
                guard !tags.isEmpty else { continue }
                for id in meaning.ids {
                    guard let source = reading.code.sources[id], line.holds(for: source) == true,
                        let tag = TagMeaning.all(of: source).first(where: tags.contains)
                    else { continue }
                    objects[tag, default: []].insert(id)
                }
            }
        }
        return objects
    }
}
