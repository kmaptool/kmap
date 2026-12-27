import Foundation

/// The raw value of a tag, `picnic site`, names an object only where nothing else does. The rules
/// that give it as a name stay as they are, since a sheet quotes them.
struct RawValuePass: RulePass {
    private struct Statement {
        /// The number of its first line.
        let line: Int
        let condition: String
        let text: String
        /// The line after it, where the object goes on without the name that it was given.
        let next: Int?
    }

    private static let marker = "# --- kmap: raw values of tags"
    private static let action = #/name=('\$\{\w+(?:\|subst:"_=> ")?\}')/#

    func apply(to files: RuleFiles, log: Log) throws {
        for file in RuleFiles.drawing { try files.amend(file, unlessMarked: Self.marker, change: Self.put) }
    }

    private static func put(into text: inout String) -> Bool {
        let named = statements(of: text).compactMap { statement in
            statement.text.firstMatch(of: action).map { (statement: statement, value: $0.output.1) }
        }
        guard !named.isEmpty else { return false }
        var lines = text.components(separatedBy: "\n")
        for (statement, value) in named.reversed() {
            // The name of a fence is not that of the school inside.
            if let next = statement.next { lines.insert("kmap:raw=* { delete kmap:raw }", at: next) }
            lines.insert("(\(statement.condition)) & name!=* { set kmap:raw=\(value) }", at: statement.line)
        }
        text = lines.joined(separator: "\n")
        RuleText.prependToFinalize("\(marker) off\nkmap:raw=* { delete name }", in: &text)
        RuleText.appendToFinalize("\(marker)\nkmap:raw=* { name '${kmap:raw}' }", in: &text)
        return true
    }

    /// In order.
    private static func statements(of text: String) -> [Statement] {
        let rules = TypeRuleReader.rules(in: text), taken = Set(rules.flatMap { $0.line...$0.end })
        let typed = rules.map { rule in
            Statement(
                line: rule.line,
                condition: RuleCondition.withoutActions(rule.condition).trimmingCharacters(in: .whitespaces),
                text: rule.raw,
                next: rule.changesACopy ? rule.end + 1 : nil
            )
        }
        let body = text.components(separatedBy: "\n<finalize>")[0].components(separatedBy: "\n")
        let untyped = body.enumerated().compactMap { at, line -> Statement? in
            guard !taken.contains(at), !line.hasPrefix("#"), line.contains("{"),
                let condition = RuleText.condition(of: line)
            else { return nil }
            return Statement(line: at, condition: condition, text: line, next: nil)
        }
        return (typed + untyped).sorted { $0.line < $1.line }
    }
}
