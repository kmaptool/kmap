import Foundation

/// What a foreign code's witnesses meant, before anything has been decided.
struct CodeReading {
    let key: String
    let code: CodeEvidence
    let buckets: [String: MeaningBucket]
    /// Witnesses that meant anything at all.
    let meant: Int
    /// Absent from the default rules. A default code writes nothing, but its witnesses count
    /// towards who owns a meaning.
    let foreign: Bool

    /// The noise floor: below it a meaning is a side-tag.
    var floor: Int { max(DeriveThresholds.fewestWitnesses, Int(Double(meant) * DeriveThresholds.noise)) }

    /// Whether plain buildings are most of what the code draws.
    var drawsBuildings: Bool {
        let most = buckets.values.max { ($0.count, $1.name) < ($1.count, $0.name) }
        return most.map { DeriveKeys.key(of: $0.name) == TagMeaning.buildingKey } ?? false
    }

    func meant(at zoom: Int) -> Int { buckets.values.reduce(0) { $0 + ($1.resolutions[zoom] ?? 0) } }

    /// What it draws of the objects that the rule may draw; nil for too few.
    func claim(on line: DefaultRuleLine) -> CodeClaim? {
        var claim: CodeClaim = (code.type, 0, [], [:], [:])
        for meaning in buckets.values
        where meaning.lines.contains(where: { $0.file == line.file && $0.text == line.text }) {
            claim.ids.formUnion(meaning.ids)
            claim.tags.merge(meaning.tags, uniquingKeysWith: +)
            claim.resolutions.merge(meaning.resolutions, uniquingKeysWith: +)
        }
        guard claim.ids.count >= DeriveThresholds.fewestWitnesses else { return nil }
        claim.weight = claim.ids.count
        claim.resolutions = DeriveThresholds.steadyZooms(claim.resolutions)
        return claim
    }

    /// Widened by the rules of the other tags this code leads.
    func widened(rules: DefaultRuleBook, tagLeader: [String: Int]) -> CodeReading {
        var buckets = self.buckets
        for (bucket, meaning) in self.buckets {
            let kind = code.kind
            let led = meaning.tags.filter { tag, count in
                tag != meaning.name && count >= DeriveThresholds.fewestWitnesses
                    && count >= tagLeader["\(kind.rawValue)@\(tag)"] ?? count
            }
            guard !led.isEmpty else { continue }
            var seen = Set(meaning.lines.map { $0.file + ":" + $0.text })
            for tag in led.keys.sorted() {
                for line in rules.lines(for: tag, kind: kind) ?? []
                where seen.insert(line.file + ":" + line.text).inserted {
                    buckets[bucket]?.lines.append(line)
                }
            }
        }
        return CodeReading(key: key, code: code, buckets: buckets, meant: meant, foreign: foreign)
    }
}
