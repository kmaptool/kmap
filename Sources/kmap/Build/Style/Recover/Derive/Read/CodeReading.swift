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
