/// What the objects of a code mean, by the rules that draw them.
struct MeaningReader {
    let rules: DefaultRuleBook
    let kind: ElementKind
    private let absent: AbsentTags
    /// Few tags have many objects.
    private var linesOfTag: [String: [DefaultRuleLine]] = [:]

    init(rules: DefaultRuleBook, kind: ElementKind) {
        self.rules = rules
        self.kind = kind
        // What draws a point was found by a node.
        absent = AbsentTags(made: rules.absent.made, isNode: kind == .point)
    }

    /// The most telling tag that opens a rule, else the most telling: a border that is a suburb too
    /// is drawn as the suburb. A building is told apart by its own tag and is no second meaning.
    mutating func meaning(of tags: [String: String]) -> (tag: String, opened: DefaultRuleLine?)? {
        // For an area code coastline ways witness nothing: land, beaches and reserves are cut from
        // them.
        guard let first = TagMeaning.of(tags), kind != .area || first != TagMeaning.coastline else { return nil }
        if let rule = opened(by: first, of: tags) { return (first, rule) }
        for tag in TagMeaning.all(of: tags).dropFirst() where DeriveKeys.key(of: tag) != TagMeaning.buildingKey {
            if let rule = opened(by: tag, of: tags) { return (tag, rule) }
        }
        return (first, nil)
    }

    private mutating func opened(by tag: String, of tags: [String: String]) -> DefaultRuleLine? {
        if linesOfTag[tag] == nil { linesOfTag[tag] = rules.lines(for: tag, kind: kind) ?? [] }
        return linesOfTag[tag]?.first { $0.holds(for: tags, absent: absent) != false }
    }
}
