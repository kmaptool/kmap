import Foundation

/// Their look on kmap's numbers, from the neutral rules where given: the last build's rules lack
/// what it hid.
struct RecoveredLook {
    let typ: TypBinary?
    let log: Log
    let rulesDirectory: URL?

    func write(into report: inout RecoveryReport) {
        guard let typ else {
            log.append("the map carries no TYP — there is no look to recover")
            return
        }
        let theirs = TypSource.parse(TypDecompiler.source(typ))
        guard
            let rules = RuleSetIndex.read(
                styleDirectory: rulesDirectory ?? StyleFolders.base
            )
        else {
            log.warn("kmap's own rules are not materialized yet — build once, then recover")
            return
        }
        var zooms: [String: [Int: Int]] = [:]
        for (key, outcome) in report.outcomes { zooms[key] = outcome.resolutions }
        let ported = PortMapping(
            codesByTag: report.codesByTag,
            rules: rules,
            theirZooms: zooms,
            theirTyp: theirs,
            theirAreas: report.areaByTag
        ).ported()
        report.codePage = theirs.codePage
        report.style = PortTyp.typ(
            from: theirs,
            ported: ported,
            familyID: theirs.familyID,
            productID: theirs.productID,
            codePage: theirs.codePage,
            unstyled: PortCoverage.leftToTheDevice(
                codesByTag: report.codesByTag,
                rules: rules,
                theirTyp: theirs,
                ported: ported
            ),
            twinsAs: PortTwins.twinsAs(StylePort.drawn(ported), rules: rules)
        )
        // The picture of a ground number is drawn by the ground.
        let drawn = StylePort.drawn(ported)
        report.ported = Dictionary(grouping: drawn, by: \.kind).mapValues(\.count)
        report.contested = drawn.filter { !$0.rivals.isEmpty }
        report.uncovered = PortCoverage.uncovered(
            codesByTag: report.codesByTag,
            rules: rules,
            theirs: theirs,
            ported: drawn
        )
        let counted = report.ported.map { "\($0.value) \($0.key.plural)" }.sorted()
        log.append(
            counted.isEmpty
                ? "nothing recovered onto kmap's numbers"
                : "recovered " + counted.joined(separator: ", ") + " onto kmap's numbers"
        )
    }
}
