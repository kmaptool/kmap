import Foundation

/// No rule draws a number at a zoom where their map has none of it, though it has the number.
struct SheetZooms {
    let rules: DefaultRuleBook
    let numbers: NumberLevels
    var witnesses = RuleWitnesses()

    func kept(in sheet: [String], already: Set<String>) -> [String] {
        var out: [String] = [], new: [String] = []
        var kind: ElementKind?, old: [String] = []
        func close() {
            guard !new.isEmpty else { return }
            let replaced = DefaultRuleLine(file: "", rule: old)
            let kept = RuleText.rules(in: new).flatMap { rule in kind.map { drawn(rule, $0, for: replaced) } ?? [rule] }
            out += SheetRuleText.keeping([], under: kept)
            new = []
        }
        for row in sheet {
            if row.hasPrefix("+ ") {
                new.append(String(row.dropFirst(2)))
                continue
            }
            close()
            if row.hasPrefix("@@ ") {
                kind = rules.kind(ofFile: String(row.dropFirst(3)))
                old = []
            }
            if row.hasPrefix("- ") { old.append(String(row.dropFirst(2))) }
            out.append(row)
        }
        close()
        for kind in ElementKind.allCases {
            for line in rules.allLines(forKind: DefaultRuleBook.file(for: kind)) + rules.unopened(kind)
            where !already.contains(line.text) {
                let rule = line.continuation.map { [line.text, $0] } ?? [line.text],
                    drawn = drawn(rule, kind, for: line)
                guard drawn != [rule] else { continue }
                out += ["@@ \(line.file)"] + rule.map { "- " + $0 } + SheetRuleText.keeping([], under: drawn)
            }
        }
        return out
    }

    /// The rule at the zooms that have its number: 1 for each run of them, all but the last going on,
    /// or at the nearest where none has it. A road loses no zoom in the middle.
    /// - Parameter replaced: the rule of kmap that it stands for.
    private func drawn(_ rule: [String], _ kind: ElementKind, for replaced: DefaultRuleLine?) -> [[String]] {
        guard !SheetRuleText.isHidden(rule), !rule.contains(where: MapMark.isDrawn),
            let line = DefaultRuleLine(file: "", rule: rule), let number = line.number,
            let band = SheetRuleText.band(of: rule)
        else { return [rule] }
        let empty = empty(number, kind, for: replaced)
        var runs: [ZoomBand] = []
        for zoom in band.low...max(band.low, band.high) where !empty.contains(zoom) {
            if let last = runs.last, last.high == zoom - 1 {
                runs[runs.count - 1].high = zoom
            } else {
                runs.append(ZoomBand(low: zoom, high: zoom))
            }
        }
        if let replaced { runs = own(runs, of: number, kind, for: replaced) }
        guard let first = runs.first else {
            guard !line.isRoad, let nearest = nearest(to: band, without: empty) else { return [rule] }
            return [SheetRuleText.pinned(rule, to: ZoomBand(low: nearest, high: nearest))]
        }
        guard runs != [band] else { return [rule] }
        if line.isRoad { return [SheetRuleText.pinned(rule, to: ZoomBand(low: first.low, high: band.high))] }
        return runs.dropLast().map { SheetRuleText.pinned(line.layered(to: number), to: $0) }
            + [SheetRuleText.pinned(rule, to: runs[runs.count - 1])]
    }

    /// The zooms without the number, or where the few with it are not of the rule. A rule that was not seen
    /// may be of these few: walls on the number of all fences.
    private func empty(_ number: Int, _ kind: ElementKind, for replaced: DefaultRuleLine?) -> ZoomSet {
        guard let seen = replaced.flatMap({ witnesses.own($0, kind)[number]?.zooms }),
            seen.values.contains(where: { $0 >= DeriveThresholds.fewestWitnesses })
        else { return numbers.empty(kind, number) }
        let held = DeriveThresholds.held(seen), all = witnesses.zooms(of: number, kind).values.max() ?? 0
        // Where none of the rule was seen, the number has to be there by as much as is of the rule.
        let share = min(1, Double(seen.values.max() ?? 0) / Double(max(all, 1)))
        let unseen = numbers.empty(kind, number, strays: DeriveThresholds.stray * share).filter { seen[$0] == nil }
        var empty = ZoomSet(numbers.empty(kind, number, strays: DeriveThresholds.noise).filter { !held.contains($0) })
        empty.formUnion(ZoomSet(unseen))
        return empty
    }

    /// Of the runs without those where the number was seen on objects of other rules alone.
    private func own(
        _ runs: [ZoomBand],
        of number: Int,
        _ kind: ElementKind,
        for replaced: DefaultRuleLine
    ) -> [ZoomBand] {
        guard runs.count > 1, let seen = witnesses.own(replaced, kind)[number]?.zooms else { return runs }
        func most(_ counts: [Int: Int], _ run: ZoomBand) -> Int {
            counts.filter { run.low <= $0.key && $0.key <= run.high }.values.max() ?? 0
        }
        guard runs.contains(where: { most(seen, $0) >= DeriveThresholds.fewestWitnesses }) else { return runs }
        let all = witnesses.zooms(of: number, kind)
        return runs.filter { most(seen, $0) > 0 || most(all, $0) < DeriveThresholds.fewestWitnesses }
    }

    private func nearest(to band: ZoomBand, without empty: ZoomSet) -> Int? {
        (0...GarminGrid.fullResolution).filter { !empty.contains($0) }
            .min { distance($0, band) < distance($1, band) }
    }

    private func distance(_ zoom: Int, _ band: ZoomBand) -> Int { max(band.low - zoom, zoom - band.high) }
}
