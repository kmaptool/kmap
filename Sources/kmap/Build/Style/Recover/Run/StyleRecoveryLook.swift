import Foundation

extension StyleRecovery {
    /// How often and over how much ground each meaning is drawn with each code. A building claimed
    /// by 1 of `claimants` is a meaning of its own.
    /// - Returns: the code of claimed buildings, how many it draws, and how many were found.
    @discardableResult
    static func ledger(
        _ evidence: Evidence,
        into report: inout Report,
        claimedBy claimants: Set<String> = [],
        stop: StopFlag = StopFlag()
    ) throws -> (code: String?, drawn: Int, buildings: Int) {
        // In the order of the code, so the sums are the same on any number of cores.
        let codes = Array(evidence.codes)
        let layer = claimedBuildingCode(in: codes, claimedBy: claimants, stop: stop)
        let order = claimOrder(claimants)
        let tallies = Lanes.map(codes.count, lanes: codes.count) { at in
            var counts: [String: Int] = [:]
            var areas: [String: Double] = [:]
            let code = codes[at].value
            let draws = codes[at].key == layer.code
            var read = 0
            for (id, tags) in code.sources {
                read += 1
                if read % StyleRecovery.progressStride == 0, stop.isRaised { break }
                let claimed = draws && claimant(of: tags, among: order) != nil
                guard let tag = claimed ? StylePort.claimedBuilding : DefaultRuleBook.meaning(of: tags) else {
                    continue
                }
                counts[tag, default: 0] += 1
                if let area = code.extent[id] { areas[tag, default: 0] += area }
            }
            return (counts, areas)
        }
        if stop.isRaised { throw CancellationError() }
        for (at, (key, _)) in codes.enumerated() {
            for (tag, count) in tallies[at].0 { report.codesByTag[tag, default: [:]][key] = count }
            for (tag, area) in tallies[at].1 { report.areaByTag[tag, default: [:]][key] = area }
        }
        if layer.buildings > 0 { report.groundTags[StylePort.claimedBuilding] = layer.buildings }
        return layer
    }

    /// Only a code their TYP paints can paint the wrong thing.
    static func typDefined(in img: URL) -> [ElementDumper.Kind: Set<Int>] {
        var typDefined: [ElementDumper.Kind: Set<Int>] = [:]
        let typScratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("recover-\(UUID().uuidString).typ")
        if ImgContainer.extractTYP(from: img, to: typScratch),
            let typ = try? TypBinary.read(typScratch)
        {
            typDefined[.area] = Set(typ.polygons.map(\.code))
            typDefined[.line] = Set(typ.lines.map(\.code))
            typDefined[.point] = Set(typ.points.map(\.code))
        }
        FileTools.removeIfPresent(typScratch)
        return typDefined
    }

    /// Their look on kmap's numbers. Those come from the neutral rules where given, as the rules
    /// of the last build lack what it hid.
    static func recoverStyle(
        from img: URL,
        into report: inout Report,
        log: Log,
        rulesDirectory: URL?
    ) {
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("recovered-\(UUID().uuidString).typ")
        defer { FileTools.removeIfPresent(scratch) }
        guard ImgContainer.extractTYP(from: img, to: scratch),
            let binary = try? TypBinary.read(scratch)
        else {
            log.append("the map carries no TYP — there is no look to recover")
            return
        }
        let theirs = TypSource.parse(TypDecompiler.source(binary))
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
        let ported = StylePort.map(
            codesByTag: report.codesByTag,
            rules: rules,
            theirZooms: zooms,
            theirTyp: theirs,
            theirAreas: report.areaByTag
        )
        report.codePage = theirs.codePage
        report.style = StylePort.typ(
            from: theirs,
            ported: ported,
            familyID: theirs.familyID,
            productID: theirs.productID,
            codePage: theirs.codePage,
            unstyled: StylePort.leftToTheDevice(
                codesByTag: report.codesByTag,
                rules: rules,
                theirTyp: theirs,
                ported: ported
            ),
            twinsAs: StylePort.twinsAs(StylePort.drawn(ported), rules: rules)
        )
        // The picture of a ground number is drawn by the ground.
        let drawn = StylePort.drawn(ported)
        report.ported = Dictionary(grouping: drawn, by: \.kind).mapValues(\.count)
        report.contested = drawn.filter { !$0.rivals.isEmpty }
        report.uncovered = StylePort.uncovered(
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
