import Foundation

/// Resolves the codes into claims on kmap's rules, each against the strongest claim on its
/// meanings over all codes.
struct CodeResolver {
    /// The codes read, each bucket widened by the tags the code leads.
    let readings: [CodeReading]
    let leaders: MeaningLeaders
    let builtTags: Set<String>
    let openTags: Set<String>
    /// By code: a claim checks whether a line's own code drew the meaning.
    let readByCode: [String: CodeReading]
    let choice: MeaningChoice
    let witnesses: RuleWitnesses
    let undrawn: UndrawnRules
    private(set) var claims: RuleClaims

    init(
        readings raw: [CodeReading],
        rules: DefaultRuleBook,
        ground: [String: Int],
        witnesses: RuleWitnesses = RuleWitnesses(),
        undrawn: UndrawnRules = UndrawnRules()
    ) {
        let leaders = MeaningLeaders(of: raw)
        let readings = raw.map { $0.widened(rules: rules, tagLeader: leaders.tag) }
        self.readings = readings
        self.leaders = leaders
        (builtTags, openTags) = leaders.classedTags()
        var byCode: [String: CodeReading] = [:]
        for entry in readings { byCode[DeriveKeys.code(entry.code.kind, entry.code.type)] = entry }
        readByCode = byCode
        self.witnesses = witnesses
        self.undrawn = undrawn
        choice = MeaningChoice(leaders: leaders, ground: ground, undrawn: undrawn)
        claims = RuleClaims(defaultsOf: readings)
    }

    /// Never silenced.
    var witnessed: WitnessedRules {
        var witnessed = WitnessedRules()
        for entry in readings {
            for (_, bucket) in entry.buckets {
                // On the number of the rule itself 1 witness is enough.
                for line in bucket.lines {
                    let isOwnNumber = line.emits(entry.code.type)
                    guard isOwnNumber || bucket.count >= DeriveThresholds.fewestWitnesses else { continue }
                    witnessed.insert(line, entry.code.kind, isOwnNumber: isOwnNumber)
                }
            }
        }
        return witnessed
    }

    mutating func resolve(_ entry: CodeReading) -> CodeOutcome {
        let code = entry.code
        var outcome = CodeOutcome(
            kind: code.kind,
            type: code.type,
            witnesses: code.sources.count,
            elements: code.elements,
            unmatched: code.unmatched,
            ambiguous: code.ambiguous,
            meaning: "",
            status: .mixed,
            resolutions: code.resolutions,
            meant: entry.meant
        )

        let ranked = entry.buckets.sorted {
            ($0.value.count, $1.key) > ($1.value.count, $0.key)
        }
        // By tag: 1 tag may open several rule lines, a volcano and an active one.
        var byTag: [String: Int] = [:]
        for (_, bucket) in ranked { byTag[bucket.name, default: 0] += bucket.count }
        outcome.meaning = byTag.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(3)
            .map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")

        outcome.status = entry.meant < DeriveThresholds.scarce ? .singleWitness : .mixed
        guard code.sources.count >= 2 else {
            outcome.status = .singleWitness
            return outcome
        }
        // Half of the matches meaning nothing makes the code untrustworthy.
        guard entry.meant >= 2, entry.meant * 2 >= code.sources.count else { return outcome }

        guard
            let chosen = choice.meanings(
                of: entry,
                ranked: ranked,
                outcome: &outcome
            )
        else { return outcome }

        // A meaning belongs to the code drawing most of it.
        outcome.status = .resolved
        claims.judge(
            DeriveKeys.code(code.kind, code.type),
            CodeVerdict(
                agrees: chosen.contains { $0.value.lines.contains { $0.emits(code.type) } },
                meaning: outcome.meaning
            )
        )
        let mine = chosen.filter { choice.isOwn($0, of: entry) }
        if mine.isEmpty { outcome.meaning += " — another code draws these" }
        for (bucket, meaning) in mine {
            place(meaning, of: bucket, for: entry)
        }
        return outcome
    }

    private mutating func place(
        _ meaning: MeaningBucket,
        of bucket: String,
        for entry: CodeReading
    ) {
        let code = entry.code
        // Their map draws this tag's buildings as buildings: re-aiming would take them along, so
        // the code gets a rule leaving them to the building rule.
        let openOnly =
            !meaning.isBuilt
            && meaning.tags.keys.contains {
                builtTags.contains("\(code.kind.rawValue)@\($0)")
            }
        let reAims = meaning.lines.contains { !$0.emits(code.type) }
        guard !meaning.lines.isEmpty, !(openOnly && reAims) else {
            for (tag, witnesses) in meaning.tags.sorted(by: { $0.key < $1.key })
            where witnesses >= entry.floor
                || (witnesses >= DeriveThresholds.fewestOutright
                    && witnesses >= leaders.tag[
                        "\(code.kind.rawValue)@\(tag)"
                    ] ?? witnesses)
            {
                guard choice.isDrawnEnough(tag, witnesses), !undrawn.contains(withoutRule: tag, code.kind)
                else { continue }
                claims.add(
                    RuleAddition(
                        tag: tag,
                        key: DeriveKeys.key(of: tag),
                        type: code.type,
                        witnesses: witnesses,
                        ids: meaning.ids,
                        resolutions: meaning.resolutions,
                        openOnly: openOnly
                    ),
                    kind: code.kind
                )
            }
            return
        }
        // Buildings drawn as buildings on a rule open ground matches too: the rule is narrowed,
        // not re-aimed. The number of all buildings tells it by itself.
        let isOfAllBuildings =
            entry.drawsBuildings && !meaning.tags.keys.contains { DeriveKeys.key(of: $0) == TagMeaning.buildingKey }
        if meaning.isBuilt,
            isOfAllBuildings
                || meaning.tags.keys.contains(where: {
                    openTags.contains("\(code.kind.rawValue)@\($0)")
                })
        {
            for line in meaning.lines where !line.emits(code.type) {
                claims.narrow(line)
            }
            return
        }
        for line in meaning.lines where !line.emits(code.type) {
            // A line whose own code drew these tags stands at the zooms that it did: the map splits
            // the meaning, and the splitter gives each code its alternatives.
            if !entry.foreign,
                let own = Int(line.code, radix: 16),
                let held = readByCode[DeriveKeys.code(code.kind, own)]?.buckets[bucket],
                held.count >= DeriveThresholds.fewestWitnesses,
                Self.isBeside(meaning.ids, held.ids)
                    ? isOfItsRule(entry) || !Self.isBeside(held.ids, meaning.ids) : !isStray(own, on: line, code.kind),
                !meaning.isStroke(besides: Set(held.resolutions.keys)),
                Self.drewKinds(of: meaning, held, isSplit: isSplit(line))
            {
                if Self.isBeside(meaning.ids, held.ids) { claims.setBeside(code.type, line) }
                continue
            }
            claims.claim(line, by: code, meaning: meaning)
        }
    }

    /// Whether a code drew most of its objects beside the rule's own number, not in place of it: a border is
    /// drawn once for each of its levels.
    private static func isBeside(_ drawn: Set<Int64>, _ own: Set<Int64>) -> Bool {
        drawn.intersection(own).count * 2 > drawn.count
    }

    /// Whether the rule's own number draws the kinds that a code drew. Where the sheet can give each
    /// code its own kinds, those must be most of the code's, and no strays of the number.
    private static func drewKinds(of meaning: MeaningBucket, _ own: MeaningBucket, isSplit: Bool) -> Bool {
        let shared = meaning.tags.filter { tag, count in
            let held = own.tags[tag] ?? 0
            return held >= DeriveThresholds.fewestWitnesses
                && (!isSplit || Double(held) >= DeriveThresholds.stray * Double(count))
        }
        guard isSplit else { return !shared.isEmpty }
        let all = meaning.tags.values.reduce(0, +)
        return Double(shared.values.reduce(0, +)) >= DeriveThresholds.sameElements * Double(all)
    }

    /// Whether a code draws the objects of its rule in kmap. A number of another meaning is as good as foreign.
    private func isOfItsRule(_ entry: CodeReading) -> Bool {
        entry.buckets.values.contains { meaning in
            meaning.count >= entry.floor && meaning.lines.contains { $0.emits(entry.code.type) }
        }
    }

    /// Whether another code drew most objects of the rule: nearly all where the sheet can give each
    /// code its own alternatives. A road stands with any, as it is routed by its number.
    private func isStray(_ own: Int, on line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        let drawn = witnesses.of(line, kind)
        guard !line.isRoad, let most = drawn.values.map(\.count).max() else { return false }
        return Double(drawn[own]?.count ?? 0) < (isSplit(line) ? DeriveThresholds.stray : 1) * Double(most)
    }

    /// Whether the sheet can give each code its own alternatives of a rule.
    private func isSplit(_ line: DefaultRuleLine) -> Bool {
        !line.isRoad
            && (RuleNarrowing.leadingGroup(of: line.text) != nil || RuleNarrowing.wildcardHead(of: line.text) != nil)
    }
}
