/// Names a rule in the rule files and in the sheet alike.
struct RuleName: Hashable {
    let condition: String
    let code: Int

    init?(_ line: DefaultRuleLine) {
        guard let condition = RuleText.condition(of: line.text), let code = line.number else { return nil }
        self.condition = condition
        self.code = code
    }

    init?(_ statement: StyleStatement) {
        guard let code = statement.code else { return nil }
        condition = statement.condition
        self.code = code
    }
}
