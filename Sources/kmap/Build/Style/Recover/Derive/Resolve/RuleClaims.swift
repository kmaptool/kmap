import Foundation

struct RuleClaims {
    /// By file and text: the same spelling in `lines` and `polygons` is 2 rules.
    private(set) var rules: [String: ClaimedRule] = [:]
    /// Drawn on buildings as buildings and on open ground its own way: narrowed, so the buildings
    /// fall through.
    private(set) var narrowed: [String: DefaultRuleLine] = [:]
    private(set) var additions: [ElementKind: [RuleAddition]] = [:]
    private(set) var verdicts: [String: CodeVerdict] = [:]

    /// A default code claims the lines it emits; a code painted over the same elements becomes a
    /// layer above it.
    init(defaultsOf readings: [CodeReading]) {
        for entry in readings where !entry.foreign {
            for (_, meaning) in entry.buckets where meaning.count >= entry.floor {
                for line in meaning.lines where line.emits(entry.code.type) {
                    claim(line, by: entry.code.type, meaning: meaning)
                }
            }
        }
    }

    mutating func claim(_ line: DefaultRuleLine, by type: Int, meaning: MeaningBucket) {
        rules[line.file + ":" + line.text, default: ClaimedRule(lines: [line])].codes.append(
            (type, meaning.count, meaning.ids, meaning.tags, meaning.resolutions)
        )
    }

    mutating func narrow(_ line: DefaultRuleLine) {
        narrowed[line.file + ":" + line.text] = line
    }

    mutating func add(_ addition: RuleAddition, kind: ElementKind) {
        additions[kind, default: []].append(addition)
    }

    mutating func judge(_ code: String, _ verdict: CodeVerdict) {
        verdicts[code] = verdict
    }
}
