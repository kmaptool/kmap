import Foundation

/// The numbers of ours that an object has: its tags go through the rules as in mkgmap, actions and
/// all. An area goes through the rules for lines first.
struct ObjectNumbers {
    private struct Rules {
        var statements: [(statement: StyleStatement, condition: RuleExpression)] = []
        /// How many of the first statements are for lines, in the rules for areas.
        var lineCount = 0
        /// The keys that each statement that draws goes by, where it has any.
        var keys: [Int: Set<String>] = [:]
        var index = StatementIndex()
        var absent = AbsentTags(areActionsRun: true)
        var told = ToldTags(of: [])
        /// The statements with a condition on the area.
        var byArea: Set<Int> = []
    }

    private static let areaKey = "area_size()", closedKey = "is_closed()"

    private let rules: [MapElementKind: Rules]

    init(directory: URL) {
        var rules: [MapElementKind: Rules] = [:]
        for kind in MapElementKind.allCases {
            var read = Rules()
            let lines = kind == .polygon ? Self.statements(of: .line, in: directory) : []
            read.lineCount = lines.count
            for (statement, condition) in lines + Self.statements(of: kind, in: directory) {
                if condition.keys.contains(where: { $0.key == Self.areaKey }) {
                    read.byArea.insert(read.statements.count)
                }
                if statement.code != nil {
                    let keys = RuleCondition.leadingPairs(of: statement.condition).map(DeriveKeys.key)
                    if !keys.isEmpty { read.keys[read.statements.count] = Set(keys) }
                }
                read.index.add(read.statements.count, asking: condition.asked)
                read.statements.append((statement, condition))
                read.absent.made.formUnion(statement.actions.compactMap(\.made))
            }
            read.absent.isNode = kind == .point
            read.told = ToldTags(of: read.statements)
            rules[kind] = read
        }
        self.rules = rules
    }

    /// The tags that decide the numbers.
    func told(_ kind: MapElementKind) -> ToldTags { rules[kind]?.told ?? ToldTags(of: []) }

    func name(of rule: Int, _ kind: MapElementKind) -> RuleName? {
        (rules[kind]?.statements[rule].statement).flatMap(RuleName.init)
    }

    /// `ObjectReading.edges`, less those by the tag that the area goes by. Threads that read 1 table for each
    /// object wait for each other: only an area without a rule needs it.
    func edges(of reading: ObjectReading, _ meaning: String) -> [Int] {
        guard !reading.edges.isEmpty, reading.rule == nil else { return reading.edges }
        let own = DeriveKeys.key(of: meaning)
        return reading.edges.filter { rules[.polygon]?.keys[$0]?.contains(own) == false }
    }

    /// - Parameter area: in map units squared, as `area_size()` has it.
    func read(_ kind: MapElementKind, _ tags: [String: String], area: Double? = nil) -> ObjectReading {
        var reading = ObjectReading()
        guard let rules = rules[kind] else { return reading }
        let given = tags
        var tags = tags
        if let area { tags[Self.areaKey] = String(area) }
        if kind == .polygon { tags[Self.closedKey] = "true" }
        var sure: Set<Int> = [], possible: Set<Int> = [], own: Int?
        var waiting = rules.index.met(by: tags)[...]
        while let at = waiting.popFirst() {
            let (statement, condition) = rules.statements[at], isForLines = at < rules.lineCount
            if rules.byArea.contains(at) { reading.isByArea = true }
            guard let holds = condition.holds(for: tags, absent: rules.absent) else {
                if let code = statement.code, !isForLines { possible.insert(code) }
                continue
            }
            guard holds else { continue }
            if let code = statement.code, !isForLines { sure.insert(code) }
            if statement.isRoad, !isForLines, reading.road == nil { reading.road = at }
            if isForLines, rules.keys[at]?.contains(where: { given[$0] != nil }) == true { reading.edges.append(at) }
            guard statement.goesOn else {
                if isForLines {
                    reading.isLine = true
                    waiting = waiting.drop { $0 < rules.lineCount }
                    continue
                }
                own = statement.code
                reading.rule = at
                break
            }
            if statement.code != nil, !isForLines { reading.passed.append(at) }
            guard statement.keepsActions else { continue }
            for action in statement.actions {
                guard let key = action.apply(to: &tags), let value = tags[key] else { continue }
                waiting = rules.index.met(waiting, after: at, by: key, value)[...]
            }
        }
        if !reading.edges.isEmpty, let rule = reading.rule {
            let own = rules.keys[rule] ?? []
            reading.edges.removeAll { own.isEmpty || rules.keys[$0]?.isDisjoint(with: own) != true }
        }
        let all = sure.union(possible)
        let isCertain = possible.isSubset(of: sure)
        reading.numbers = all.isEmpty ? nil : RuledNumbers(numbers: all, own: own, isCertain: isCertain)
        return reading
    }

    private static func statements(
        of kind: MapElementKind,
        in directory: URL
    ) -> [(statement: StyleStatement, condition: RuleExpression)] {
        StyleStatementReader.statements(of: kind.ruleFile, in: directory).compactMap { statement in
            // The road of a via ferrata is no number of the path.
            guard statement.code == nil || !statement.condition.contains(FerrataRules.ownTwin) else { return nil }
            return RuleExpression(statement.condition).map { (statement, $0) }
        }
    }
}
