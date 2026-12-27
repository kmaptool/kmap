import Foundation

struct RuleClaims {
    /// By file and text: the same spelling in `lines` and `polygons` is 2 rules.
    private(set) var rules: [String: ClaimedRule] = [:]
    /// Drawn on buildings as buildings and on open ground its own way: narrowed, so the buildings
    /// fall through.
    private(set) var narrowed: [String: DefaultRuleLine] = [:]
    private(set) var additions: [ElementKind: [RuleAddition]] = [:]
    private(set) var verdicts: [String: CodeVerdict] = [:]
    /// The codes drawn beside the number of a rule itself, by the rule.
    private var beside: [String: Set<Int>] = [:]

    /// A default code claims the lines it emits; a code painted over the same elements becomes a
    /// layer above it.
    init(defaultsOf readings: [CodeReading]) {
        for entry in readings where !entry.foreign {
            for (_, meaning) in entry.buckets where meaning.count >= entry.floor {
                for line in meaning.lines where line.emits(entry.code.type) {
                    claim(line, by: entry.code, meaning: meaning)
                }
            }
        }
    }

    mutating func claim(_ line: DefaultRuleLine, by code: CodeEvidence, meaning: MeaningBucket) {
        rules[line.file + ":" + line.text, default: ClaimedRule(kind: code.kind, lines: [line])].codes.append(
            (code.type, meaning.count, meaning.ids, meaning.tags, meaning.resolutions)
        )
    }

    mutating func narrow(_ line: DefaultRuleLine) {
        narrowed[line.file + ":" + line.text] = line
    }

    mutating func setBeside(_ code: Int, _ line: DefaultRuleLine) {
        beside[line.file + ":" + line.text, default: []].insert(code)
    }

    func isBeside(_ code: Int, _ line: DefaultRuleLine) -> Bool {
        beside[line.file + ":" + line.text]?.contains(code) == true
    }

    mutating func add(_ addition: RuleAddition, kind: ElementKind) {
        additions[kind, default: []].append(addition)
    }

    func leavingOut(_ undrawn: UndrawnRules) -> RuleClaims {
        var left = self
        left.rules = rules.filter {
            $0.value.lines.contains { [kind = $0.value.kind] in undrawn.isLeftOut($0, kind) } == false
        }
        // Only areas are buildings.
        left.narrowed = narrowed.filter { !undrawn.isLeftOut($0.value, .area) }
        return left
    }

    /// The numbers claimed for the points of a tag, nil where there are none.
    func pictures(of tag: String) -> Set<Int>? {
        let added = (additions[.point] ?? []).filter { $0.tag == tag }
        let numbers = (ruledPictures(of: tag) ?? []).union(added.map(\.type))
        return numbers.isEmpty ? nil : numbers
    }

    /// Those by the rules of ours.
    func ruledPictures(of tag: String) -> Set<Int>? {
        let ruled = rules.values.filter { $0.kind == .point }.flatMap(\.codes).filter { $0.tags[tag] != nil }
        return ruled.isEmpty ? nil : Set(ruled.map(\.type))
    }

    mutating func judge(_ code: String, _ verdict: CodeVerdict) {
        verdicts[code] = verdict
    }
}
