import Foundation

/// From evidence to a sheet.
struct StyleDerivation {
    let evidence: Evidence
    var rules: DefaultRuleBook = .load()
    /// The codes their TYP paints, per kind.
    var typDefined: [ElementKind: Set<Int>] = [:]
    /// How many things with each meaning the compared ground holds.
    var ground: [String: Int] = [:]
    var stop = StopFlag()

    func derive(into report: inout RecoveryReport) throws {
        let readings = try CodeReader(rules: rules, stop: stop).read(evidence, into: &report)

        // Every witnessed code resolves, a colliding number too: their map drew barracks as 0x1c,
        // our farmland.
        var resolver = CodeResolver(readings: readings, rules: rules, ground: ground)
        for entry in resolver.readings {
            var outcome = resolver.resolve(entry)
            if !entry.foreign {
                outcome.meaning =
                    outcome.meaning.isEmpty
                    ? "a default code" : outcome.meaning + " — a default code too"
            }
            report.outcomes[entry.key] = outcome
        }

        var writer = SheetWriter(
            claims: resolver.claims,
            witnessedSlots: resolver.witnessedSlots,
            typDefined: typDefined,
            rules: rules
        )
        report.sheet = writer.write().joined(separator: "\n")
    }
}
