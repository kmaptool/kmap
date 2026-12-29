import Foundation

/// Their look on kmap's numbers, from the neutral rules where given: the last build's rules lack
/// what it hid.
struct RecoveredLook {
    /// Nil where no TYP was read from the map.
    let theirs: TypSource?
    private let log: Log
    private let rules: RuleSetIndex?

    init(typ: TypBinary?, log: Log, rulesDirectory: URL?) {
        theirs = typ.map { TypSource.parse(TypDecompiler.source($0)) }
        rules = RuleSetIndex.read(styleDirectory: rulesDirectory ?? StyleFolders.base)
        self.log = log
    }

    /// - Parameter zooms: how often each of their codes was seen at each.
    func mapping(_ report: RecoveryReport, zooms: [String: [Int: Int]]) -> PortMapping? {
        guard let theirs, let rules else { return nil }
        return PortMapping(
            codesByTag: report.codesByTag,
            theirExtents: report.extentByTag,
            rules: rules,
            theirZooms: zooms,
            theirTyp: theirs,
            byNumbers: report.byNumbers,
            ground: report.ground
        )
    }

    func write(_ ported: [PortedCode], into report: inout RecoveryReport) {
        guard let theirs else {
            log.append("no TYP was read from the map — there is no look to recover")
            return
        }
        guard let rules else {
            log.warn("kmap's own rules are not materialized yet — build once, then recover")
            return
        }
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
