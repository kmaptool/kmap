import Foundation

struct RuleExpressionParser {
    private var rest: Substring

    init(_ text: String) { rest = text[...] }

    /// Nil where the whole text is no condition.
    mutating func read() -> RuleExpression? {
        guard let read = alternatives() else { return nil }
        skipBlanks()
        return rest.isEmpty ? read : nil
    }

    private mutating func alternatives() -> RuleExpression? {
        list(by: "|") { $0.conjunction() }.map { $0.count == 1 ? $0[0] : .any($0) }
    }

    private mutating func conjunction() -> RuleExpression? {
        list(by: "&") { $0.part() }.map { $0.count == 1 ? $0[0] : .all($0) }
    }

    private mutating func list(
        by separator: Character,
        _ next: (inout RuleExpressionParser) -> RuleExpression?
    ) -> [RuleExpression]? {
        var parts: [RuleExpression] = []
        repeat {
            guard let part = next(&self) else { return nil }
            parts.append(part)
        } while take(separator)
        return parts
    }

    private mutating func part() -> RuleExpression? {
        if take("!") { return part().map { .not($0) } }
        if take("(") {
            guard let group = alternatives(), take(")") else { return nil }
            return group
        }
        let text = term()
        return text.isEmpty ? nil : .term(DefaultRuleTerm(text))
    }

    /// Down to the next sign of a condition outside quotes and the brackets of a function.
    private mutating func term() -> String {
        var quote: Character?, depth = 0
        let end =
            rest.firstIndex { sign in
                if let open = quote {
                    if sign == open { quote = nil }
                    return false
                }
                switch sign {
                case "'", "\"": quote = sign
                case "(": depth += 1
                case ")":
                    if depth == 0 { return true }
                    depth -= 1
                case "&", "|": return depth == 0
                default: break
                }
                return false
            } ?? rest.endIndex
        defer { rest = rest[end...] }
        return rest[..<end].trimmingCharacters(in: .whitespaces)
    }

    private mutating func take(_ sign: Character) -> Bool {
        skipBlanks()
        guard rest.first == sign else { return false }
        rest.removeFirst()
        return true
    }

    private mutating func skipBlanks() { rest = rest.drop(while: \.isWhitespace) }
}
