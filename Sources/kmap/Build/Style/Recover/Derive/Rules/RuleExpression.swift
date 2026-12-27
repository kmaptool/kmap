/// The condition of a rule, as mkgmap reads it: `&` before `|`, `!` and groups.
indirect enum RuleExpression {
    case term(DefaultRuleTerm)
    case not(RuleExpression)
    case all([RuleExpression])
    case any([RuleExpression])

    /// Nil where the text is no condition.
    init?(_ text: String) {
        var parser = RuleExpressionParser(text)
        guard let read = parser.read() else { return nil }
        self = read
    }

    /// The tags without any of which the condition does not hold, each with its value where it
    /// asks for 1. Nil where it may hold without any.
    var asked: [(key: String, value: String?)]? {
        switch self {
        case .term(let term): return term.asked.map { [$0] }
        case .not: return nil
        case .all(let parts): return parts.compactMap(\.asked).min { Self.breadth($0) < Self.breadth($1) }
        case .any(let parts):
            let all = parts.map(\.asked)
            return all.contains { $0 == nil } ? nil : all.flatMap { $0 ?? [] }
        }
    }

    /// The keys of all its terms, and whether each counts by its value.
    var keys: [(key: String, isCompared: Bool)] {
        switch self {
        case .term(let term): return term.compared.map { [$0] } ?? []
        case .not(let other): return other.keys
        case .all(let parts), .any(let parts): return parts.flatMap(\.keys)
        }
    }

    /// Nil where a term that decides cannot be judged.
    func holds(for tags: [String: String], absent: AbsentTags = AbsentTags()) -> Bool? {
        switch self {
        case .term(let term): return term.holds(for: tags, absent: absent)
        case .not(let other): return other.holds(for: tags, absent: absent).map { !$0 }
        case .all(let parts): return Self.first(false, of: parts, for: tags, absent: absent)
        case .any(let parts): return Self.first(true, of: parts, for: tags, absent: absent)
        }
    }

    /// A key alone is wider than any list of values. Tags that OSM does not have come last: an
    /// object may get them after it was read.
    private static func breadth(_ asked: [(key: String, value: String?)]) -> (Int, Int, Int) {
        (asked.count { AbsentTags.isAdded($0.key) }, asked.count { $0.value == nil }, asked.count)
    }

    /// 1 part with the value decides. Else all have the other, or it is not known.
    private static func first(
        _ value: Bool,
        of parts: [RuleExpression],
        for tags: [String: String],
        absent: AbsentTags
    ) -> Bool? {
        var isKnown = true
        for part in parts {
            guard let held = part.holds(for: tags, absent: absent) else {
                isKnown = false
                continue
            }
            if held == value { return value }
        }
        return isKnown ? !value : nil
    }
}
