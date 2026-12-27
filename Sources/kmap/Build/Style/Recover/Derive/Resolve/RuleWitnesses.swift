/// What of theirs drew the objects of each rule of ours.
struct RuleWitnesses {
    var numbers = NumberWitnesses()
    /// By rule: how many objects each code of theirs drew.
    private(set) var rules: [MapElementKind: [RuleName: [Int: ZoomTally]]] = [:]
    /// The same for the rules that go on.
    private(set) var passed: [MapElementKind: [RuleName: [Int: ZoomTally]]] = [:]
    /// The same by the rule that routes the object, whichever ends its reading.
    private(set) var roads: [RuleName: [Int: Int]] = [:]

    init() {}

    init(_ report: RecoveryReport, _ names: ObjectNumbers?) {
        numbers = NumberWitnesses(report.byNumbers)
        rules = Self.named(report.byRule, names)
        passed = Self.named(report.byPassedRule, names)
        for (rule, drawn) in report.byRoad {
            guard let name = names?.name(of: rule, .line) else { continue }
            roads[name, default: [:]].merge(drawn, uniquingKeysWith: +)
        }
    }

    /// The number that routes most of the objects of a road, unless too few tell.
    func roadNumber(of line: DefaultRuleLine, fewest: Int = DeriveThresholds.fewestOutright) -> Int? {
        Self.told(line, by: roads, uniquingKeysWith: +)
            .filter { GarminStandard.routable($0.key) && $0.value >= fewest }
            .max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    /// The same under a stroke, unless it is on few of the objects beside it.
    func roadNumber(of line: DefaultRuleLine, under stroke: Int) -> Int? {
        let ofStroke = Self.told(line, by: roads, uniquingKeysWith: +)[stroke] ?? 0
        let fewest = Int((DeriveThresholds.sameElements * Double(ofStroke)).rounded(.up))
        return roadNumber(of: line, fewest: max(DeriveThresholds.fewestOutright, fewest))
    }

    /// The same of a number that is for this road before others.
    func ownRoadNumber(of line: DefaultRuleLine) -> Int? {
        guard let number = roadNumber(of: line) else { return nil }
        let own = Self.told(line, by: roads, uniquingKeysWith: +)[number] ?? 0
        return roads.values.allSatisfy { ($0[number] ?? 0) <= own } ? number : nil
    }

    /// Of the objects of the rule alone.
    func own(_ line: DefaultRuleLine, _ kind: ElementKind) -> [Int: ZoomTally] {
        Self.told(line, by: (line.goesOn ? passed : rules)[kind.onMap] ?? [:], uniquingKeysWith: +)
    }

    /// The objects of all rules that a code of theirs drew, by zoom.
    func zooms(of code: Int, _ kind: ElementKind) -> [Int: Int] {
        (rules[kind.onMap] ?? [:]).values.reduce(into: [:]) {
            $0.merge($1[code]?.zooms ?? [:], uniquingKeysWith: +)
        }
    }

    /// Of a road, and of a rule that ends the reading of too few, all objects of the number tell.
    func of(_ line: DefaultRuleLine, _ kind: ElementKind) -> [Int: ZoomTally] {
        let drawn = (line.isRoad ? [:] : own(line, kind)).filter { $0.value.count >= DeriveThresholds.fewestWitnesses }
        guard drawn.isEmpty else { return drawn }
        return line.number.map { numbers.of($0, kind).mapValues { ZoomTally(count: $0) } } ?? [:]
    }

    /// Whether the number of a rule is a stray on its objects beside what drew most of them. Too few are
    /// told by those of all rules with the number that ask for the same key.
    func isForeign(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        guard let number = line.number else { return false }
        let fewest = DeriveThresholds.fewestWitnesses
        var drawn = own(line, kind)
        if !drawn.values.contains(where: { $0.count >= fewest }) { drawn = alike(line, kind) }
        guard let most = drawn.values.map(\.count).max(), most >= fewest else { return false }
        return Double(drawn[number]?.count ?? 0) < DeriveThresholds.stray * Double(most)
    }

    private func alike(_ line: DefaultRuleLine, _ kind: ElementKind) -> [Int: ZoomTally] {
        guard let name = RuleName(line) else { return [:] }
        let keys = Self.keys(name)
        return ((line.goesOn ? passed : rules)[kind.onMap] ?? [:])
            .filter { $0.key.code == name.code && !keys.isDisjoint(with: Self.keys($0.key)) }
            .values.reduce(into: [:]) { $0.merge($1, uniquingKeysWith: +) }
    }

    private static func keys(_ rule: RuleName) -> Set<String> {
        Set(RuleExpression(rule.condition)?.asked?.map(\.key) ?? [])
    }

    /// A rule that no object is known to have, as the build itself sets what it asks for, is told by the
    /// rules of the same thing and number.
    private static func told<Count>(
        _ line: DefaultRuleLine,
        by rules: [RuleName: [Int: Count]],
        uniquingKeysWith add: (Count, Count) -> Count
    ) -> [Int: Count] {
        guard let name = RuleName(line) else { return [:] }
        if let own = rules[name] { return own }
        let meanings = Set(line.meanings)
        return rules.filter {
            let others = RuleCondition.leadingPairs(of: $0.key.condition)
            return $0.key.code == name.code && !others.isEmpty && meanings.isSuperset(of: others)
        }
        .values.reduce(into: [:]) { $0.merge($1, uniquingKeysWith: add) }
    }

    private static func named(
        _ rules: [MapElementKind: [Int: [Int: ZoomTally]]],
        _ names: ObjectNumbers?
    ) -> [MapElementKind: [RuleName: [Int: ZoomTally]]] {
        var named: [MapElementKind: [RuleName: [Int: ZoomTally]]] = [:]
        for (kind, rules) in rules {
            for (rule, drawn) in rules {
                guard let name = names?.name(of: rule, kind) else { continue }
                named[kind, default: [:]][name, default: [:]].merge(drawn, uniquingKeysWith: +)
            }
        }
        return named
    }
}
