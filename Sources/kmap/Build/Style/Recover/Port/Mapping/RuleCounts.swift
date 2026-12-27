/// How much of the objects of each rule their map draws, by meaning.
struct RuleCounts {
    private var counts: [MapElementKind: [RuleName: [String: GroundCount]]] = [:]
    /// Of the objects that no rule draws.
    private var unruled: [MapElementKind: [String: GroundCount]] = [:]
    /// Of the objects of roads that are mapped as areas, and of the others.
    private var squares: [RuleName: [String: GroundCount]] = [:]
    private var streets: [RuleName: [String: GroundCount]] = [:]

    init() {}

    init(_ ground: GroundCensus.Counts, _ numbers: ObjectNumbers) {
        unruled = ground.mapValues { counts in
            counts.reduce(into: [:]) { byTag, one in
                guard one.key.given == .none else { return }
                byTag[one.key.tag, default: GroundCount()] += one.value
            }
        }
        counts = Dictionary(uniqueKeysWithValues: ground.map { ($0, Self.byRule($1, numbers, $0)) })
        let roads = ground[.line] ?? [:]
        squares = Self.byRule(roads.filter(\.key.isSquare), numbers, .line)
        if !squares.isEmpty { streets = Self.byRule(roads.filter { !$0.key.isSquare }, numbers, .line) }
    }

    /// Whether the map leaves out the squares of a road, of every meaning: a pier may go by the rule of a
    /// footway.
    func leavesOutSquares(of line: DefaultRuleLine) -> Bool {
        RuleName(line).flatMap { squares[$0] }.map(Self.areMostlyMissing) == true
    }

    /// Whether the map leaves out close up what a rule draws only further out.
    func leavesOutClosest(_ line: DefaultRuleLine, _ kind: MapElementKind) -> Bool {
        closest(line, kind).map(Self.areMostlyMissing) == true
    }

    func withoutRule(_ tag: String, _ kind: MapElementKind) -> GroundCount? { unruled[kind]?[tag] }

    /// A road is judged without its squares where the others tell. Nil where the rule draws too few objects,
    /// and for a rule that draws nothing at the closest zoom, which the count is of.
    func of(_ line: DefaultRuleLine, _ kind: MapElementKind) -> [String: GroundCount]? {
        guard line.isDrawnClosest else { return nil }
        let ofStreets = kind == .line ? Self.telling(RuleName(line).flatMap { streets[$0] }) : nil
        return ofStreets ?? closest(line, kind)
    }

    /// The same of any rule: what is there close up of its objects, whatever draws it.
    private func closest(_ line: DefaultRuleLine, _ kind: MapElementKind) -> [String: GroundCount]? {
        Self.telling(RuleName(line).flatMap { counts[kind]?[$0] })
    }

    private static func byRule(
        _ counts: [GroundKind: GroundCount],
        _ numbers: ObjectNumbers,
        _ kind: MapElementKind
    ) -> [RuleName: [String: GroundCount]] {
        let byRule = counts.reduce(into: [Int: [String: GroundCount]]()) { byRule, one in
            for rule in one.key.passed + [one.key.rule].compactMap({ $0 }) {
                byRule[rule, default: [:]][one.key.tag, default: GroundCount()] += one.value
            }
        }
        return byRule.reduce(into: [:]) { named, rule in
            guard let name = numbers.name(of: rule.key, kind) else { return }
            named[name, default: [:]].merge(rule.value, uniquingKeysWith: +)
        }
    }

    private static func telling(_ byTag: [String: GroundCount]?) -> [String: GroundCount]? {
        guard let byTag, byTag.values.reduce(GroundCount(), +).isTelling else { return nil }
        return byTag
    }

    /// 1 meaning that is there is enough.
    private static func areMostlyMissing(_ byTag: [String: GroundCount]) -> Bool {
        byTag.values.reduce(GroundCount(), +).isMostlyMissing
            && !byTag.values.contains { $0.isTelling && !$0.isMostlyMissing }
    }
}
