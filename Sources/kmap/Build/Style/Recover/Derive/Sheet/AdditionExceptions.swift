/// The kinds that a new rule must leave to the rules of ours below it. It was derived from
/// objects that no rule draws, but stands above all of them: a beach that is a resort too is drawn as a beach.
struct AdditionExceptions {
    let readings: [String: CodeReading]
    /// With the rules of ours rewritten.
    let sheet: SheetEntries

    /// By place in the list.
    /// - Parameter zooms: those of the new rules.
    func kinds(for additions: [RuleAddition], at zooms: [ZoomBand], _ kind: ElementKind) -> [[String]] {
        let byKey = Dictionary(grouping: additions.indices) { additions[$0].key }
        var drawn = additions.map { _ in [String: Set<Int64>]() }, otherwise = drawn
        for reading in readings.values where reading.code.kind == kind {
            for meaning in reading.buckets.values where !meaning.lines.isEmpty {
                let own = bands(of: meaning)[reading.code.type]
                for id in meaning.ids {
                    guard let source = reading.code.sources[id] else { continue }
                    for (key, value) in source {
                        for at in byKey[key] ?? [] where additions[at].takes(value) {
                            guard let tag = TagMeaning.all(of: source).first(where: { meaning.tags[$0] != nil }),
                                tag != additions[at].tag
                            else { continue }
                            let isNew = reading.code.type == additions[at].type
                            if let own, !isNew || !zooms[at].isWider(than: own) {
                                otherwise[at][tag, default: []].insert(id)
                            } else if isNew {
                                drawn[at][tag, default: []].insert(id)
                            }
                        }
                    }
                }
            }
        }
        return additions.indices.map { KindExceptions.kinds(drawn: drawn[$0], otherwise: otherwise[$0]) }
    }

    /// By the rules that draw a meaning: the first that ends the reading, and the ones before it.
    private func bands(of meaning: MeaningBucket) -> [Int: ZoomBand] {
        var bands: [Int: ZoomBand] = [:]
        for line in meaning.lines {
            bands.merge(sheet.bands(of: line)) { $0.joined(with: $1) }
            if !line.goesOn { break }
        }
        return bands
    }
}
