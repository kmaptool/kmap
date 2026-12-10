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
    private(set) var claims: RuleClaims

    init(readings raw: [CodeReading], rules: DefaultRuleBook, ground: [String: Int]) {
        let leaders = MeaningLeaders(of: raw)
        let readings = raw.map { $0.widened(rules: rules, tagLeader: leaders.tag) }
        self.readings = readings
        self.leaders = leaders
        (builtTags, openTags) = leaders.classedTags()
        var byCode: [String: CodeReading] = [:]
        for entry in readings { byCode[DeriveKeys.code(entry.code.kind, entry.code.type)] = entry }
        readByCode = byCode
        choice = MeaningChoice(leaders: leaders, ground: ground)
        claims = RuleClaims(defaultsOf: readings)
    }

    /// Rule chains their map was seen drawing: never silenced.
    var witnessedSlots: Set<String> {
        var slots = Set<String>()
        for entry in readings {
            for (_, bucket) in entry.buckets where bucket.count >= DeriveThresholds.fewestWitnesses {
                for line in bucket.lines {
                    slots.insert("\(entry.code.kind.rawValue):\(line.file):\(line.text)")
                }
            }
        }
        return slots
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
        // not re-aimed.
        if meaning.isBuilt,
            meaning.tags.keys.contains(where: {
                openTags.contains("\(code.kind.rawValue)@\($0)")
            })
        {
            for line in meaning.lines where !line.emits(code.type) {
                claims.narrow(line)
            }
            return
        }
        for line in meaning.lines where !line.emits(code.type) {
            // A line whose own code drew these tags stands: the map splits the meaning, and the
            // splitter gives each code its alternatives.
            if !entry.foreign,
                let own = Int(line.code, radix: 16),
                let held = readByCode[DeriveKeys.code(code.kind, own)]?.buckets[bucket],
                held.count >= DeriveThresholds.fewestWitnesses,
                held.tags.contains(where: { tag, count in
                    count >= DeriveThresholds.fewestWitnesses && (meaning.tags[tag] ?? 0) > 0
                })
            {
                continue
            }
            claims.claim(line, by: code.type, meaning: meaning)
        }
    }
}
