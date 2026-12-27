import Foundation

/// Which meanings a code stands for, each against the strongest claim on it over every code.
struct MeaningChoice {
    let leaders: MeaningLeaders
    /// How many things with each meaning the compared ground holds.
    let ground: [String: Int]
    var undrawn = UndrawnRules()

    /// The meanings for the sheet: above the noise floor with a rule, earning one, or in a family
    /// that did; else 1 whole family. Nil leaves the code unresolved.
    func meanings(
        of entry: CodeReading,
        ranked: [(key: String, value: MeaningBucket)],
        outcome: inout CodeOutcome
    ) -> [(key: String, value: MeaningBucket)]? {
        // Every meaning above the floor is a claim, and so is one below it this code leads: 100
        // gardens are no noise where nothing else draws gardens.
        let floor = entry.floor
        func leads(_ bucket: MeaningBucket) -> Bool {
            bucket.tags.contains { tag, count in
                count >= DeriveThresholds.fewestOutright
                    && count >= leaders.tag["\(entry.code.kind.rawValue)@\(tag)"] ?? count
                    && isDrawnEnough(tag, count)
            }
        }
        var above = ranked.filter {
            $0.value.count >= floor
                || (!$0.value.lines.isEmpty && leads($0.value))
                || leads($0.value) && isMarked($0.value, entry.code.kind)
        }
        // Once 1 member of a new family earned a rule, its key comes along. A key already drawn is
        // a side-tag.
        let families = Set(
            above.filter {
                $0.value.lines.isEmpty
                    && Double($0.value.count) >= DeriveThresholds.ownRule * Double(entry.meant)
            }.map { DeriveKeys.key(of: $0.value.name) }
        )
        // The long tail goes with its family: the poles with the power towers.
        for pair in ranked
        where pair.value.count < floor && pair.value.count >= DeriveThresholds.fewestOutright
            && families.contains(DeriveKeys.key(of: pair.value.name)) && leads(pair.value)
        {
            above.append(pair)
        }
        let wanted = above.filter { pair in
            !pair.value.lines.isEmpty
                || Double(pair.value.count) >= DeriveThresholds.ownRule * Double(entry.meant)
                || families.contains(DeriveKeys.key(of: pair.value.name))
                || leads(pair.value) && isMarked(pair.value, entry.code.kind)
        }
        let covered = wanted.reduce(0) { $0 + $1.value.count }
        // Purity counts plausible witnesses only: a meaning with no rule and no hope of one is
        // noise.
        let implausible = above.filter {
            $0.value.lines.isEmpty
                && !families.contains(DeriveKeys.key(of: $0.value.name))
                && Double($0.value.count) < DeriveThresholds.ownRule * Double(entry.meant)
        }.reduce(0) { $0 + $1.value.count }
        let plausible = max(1, entry.meant - implausible)
        if !wanted.isEmpty, Double(covered) / Double(plausible) >= DeriveThresholds.purity {
            return wanted
        }

        // 1 mark for a whole family where 1 key holds `DeriveThresholds.purity`. Members above the
        // floor go in; the tail keeps the default rules.
        let keyed = Dictionary(grouping: ranked) { DeriveKeys.key(of: $0.value.name) }
        let family = keyed.filter { !$0.key.isEmpty }
            .max { a, b in
                (a.value.reduce(0) { $0 + $1.value.count }, b.key)
                    < (b.value.reduce(0) { $0 + $1.value.count }, a.key)
            }
        let held = family?.value.reduce(0) { $0 + $1.value.count } ?? 0
        guard entry.meant >= DeriveThresholds.scarce, let family,
            Double(held) / Double(plausible) >= DeriveThresholds.purity
        else {
            if let led = mopUp(
                of: entry,
                ranked: ranked,
                outcome: &outcome
            ) {
                return led
            }
            if !above.isEmpty, above.allSatisfy({ $0.value.lines.isEmpty }) {
                outcome.status = .noRule
            }
            return nil
        }
        let chosen = family.value.filter { $0.value.count >= floor }
        if !chosen.isEmpty {
            outcome.meaning += " — one mark for \(family.key)"
            return chosen
        }
        return nil
    }

    /// Whether the code draws enough of a tag to stand for it: a handful among many is no proof.
    func isDrawnEnough(_ tag: String, _ count: Int) -> Bool {
        Double(count) >= DeriveThresholds.drawnShare * Double(ground[tag] ?? count)
    }

    /// A style may draw 1 dot for 12 icons of kmap: every meaning that the code leads outright is
    /// claimed.
    func mopUp(
        of entry: CodeReading,
        ranked: [(key: String, value: MeaningBucket)],
        outcome: inout CodeOutcome
    ) -> [(key: String, value: MeaningBucket)]? {
        let led = ranked.filter { pair in
            pair.value.tags.contains { tag, count in
                count >= DeriveThresholds.fewestOutright
                    && count >= leaders.tag["\(entry.code.kind.rawValue)@\(tag)"] ?? count
            }
        }
        guard led.count >= DeriveThresholds.fewestLed else { return nil }
        outcome.meaning += " — a mop-up mark, honoured where it leads"
        return led
    }

    func isOwn(
        _ pair: (key: String, value: MeaningBucket),
        of entry: CodeReading
    ) -> Bool {
        if Double(pair.value.count)
            >= DeriveThresholds.stray * Double(leaders.meaning[pair.key] ?? pair.value.count)
        {
            return true
        }
        // Within its class: yards are no stray of the buildings.
        let classed = DeriveKeys.classed(pair.key, pair.value)
        if Double(pair.value.count)
            >= DeriveThresholds.stray * Double(leaders.classed[classed] ?? pair.value.count)
        {
            return true
        }
        // A zoomed-out stroke must be what the code mostly draws: a reserve's hatch brushing the
        // woods is no stroke for woods.
        if let finest = pair.value.resolutions.keys.max(),
            let drawn = leaders.finest[pair.key], finest < drawn,
            pair.value.count >= DeriveThresholds.fewestStroke,
            Double(pair.value.resolutions[finest] ?? 0) >= DeriveThresholds.stray * Double(entry.meant(at: finest))
        {
            return true
        }
        // The same at a zoom where the code that draws most of them draws none.
        if let zooms = leaders.zooms[pair.key],
            pair.value.resolutions.contains(where: { zoom, count in
                !zooms.contains(zoom) && count >= DeriveThresholds.fewestStroke
                    && Double(count) >= DeriveThresholds.stray * Double(entry.meant(at: zoom))
            })
        {
            return true
        }
        // A stray on the chain may still own a tag outright: bollards under the gates.
        return pair.value.tags.contains { tag, count in
            count >= DeriveThresholds.fewestWitnesses
                && count >= leaders.tag["\(entry.code.kind.rawValue)@\(tag)"] ?? count
        }
    }

    /// Whether a meaning without a rule of ours has the code for its mark, however much else the code
    /// draws. A way has many tags: of lines and areas the code draws most of those with the tag that
    /// the map has. A building has a rule of ours.
    private func isMarked(_ bucket: MeaningBucket, _ kind: ElementKind) -> Bool {
        guard kind != .point else { return true }
        let open = bucket.count - bucket.built
        guard open >= DeriveThresholds.fewestOutright else { return false }
        return undrawn.count(withoutRule: bucket.name, kind).map { open * 2 > $0 } ?? false
    }
}
