import Foundation

/// From evidence to a sheet.
struct StyleDerivation {
    let evidence: Evidence
    var rules: DefaultRuleBook = DefaultRuleBookReader.book()
    /// The codes their TYP paints, per kind.
    var typDefined: [ElementKind: Set<Int>] = [:]
    var typ: TypSource?
    /// The recovered style.
    var ported: [PortedCode] = []
    var undrawn = UndrawnRules()
    /// How many things with each meaning the compared ground holds.
    var ground: [String: Int] = [:]
    var numbers: ObjectNumbers?
    var levels = NumberLevels()
    var areaPoints = AreaPoints()
    var stop = StopFlag()

    func derive(into report: inout RecoveryReport) throws {
        let readings = try CodeReader(rules: rules, levels: evidence.levels, stop: stop).read(evidence, into: &report)

        // Every witnessed code resolves, a colliding number too: their map drew barracks as 0x1c,
        // our farmland.
        let witnesses = RuleWitnesses(report, numbers)
        var resolver = CodeResolver(
            readings: readings,
            rules: rules,
            ground: ground,
            witnesses: witnesses,
            undrawn: undrawn
        )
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
            witnessed: resolver.witnessed,
            typDefined: typDefined,
            typ: typ,
            witnesses: witnesses,
            ported: ported,
            readings: resolver.readByCode,
            undrawn: undrawn,
            closest: evidence.levels.closeUp,
            numbers: levels,
            areaPoints: areaPoints,
            rules: rules
        )
        report.sheet = writer.write().joined(separator: "\n")
    }
}
