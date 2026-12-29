import Foundation

/// Narrows a rule to some of its objects, by the text of its condition.
enum RuleNarrowing {
    /// The condition's alternatives of bare pairs, families among them, and the text they occupy, in
    /// `(a=b | c=d) & rest` or bare `a=b | c=d`; nil for any other shape.
    static func leadingGroup(of condition: String) -> (pairs: [String], span: String)? {
        let cut =
            condition.firstIndex(of: "{") ?? RuleText.typeStart(of: condition)
            ?? condition.endIndex
        var span = String(condition[..<cut])
        if span.hasPrefix("(") {
            guard let close = span.firstIndex(of: ")") else { return nil }
            span = String(span[...close])
        } else {
            span = span.trimmingCharacters(in: .whitespaces)
        }
        var inner = span
        if inner.hasPrefix("(") { inner = String(inner.dropFirst().dropLast()) }
        guard !inner.contains("(") else { return nil }
        var pairs: [String] = []
        for alternative in inner.split(separator: "|") {
            let pair = alternative.trimmingCharacters(in: .whitespaces)
            guard
                pair.range(
                    of: "^[a-z_:]+=([a-z_0-9]+|[*])$",
                    options: .regularExpression
                ) != nil
            else { return nil }
            pairs.append(pair)
        }
        guard pairs.count > 1 else { return nil }
        return (pairs, span)
    }

    /// The head of a family condition, the `shop=*` of `shop=* & name=*`, or nil. It has no
    /// alternative.
    static func wildcardHead(of text: String) -> String? {
        guard let own = RuleText.condition(of: text) else { return nil }
        let head = own.prefix { $0 != " " }, rest = own.dropFirst(head.count)
        return head.hasSuffix("=*") && (rest.isEmpty || rest.hasPrefix(" & ")) ? String(head) : nil
    }

    /// `here`, the condition of the rule in another language, narrowed as `asked` narrows its own: to
    /// some of the alternatives, to some values of a family, or with more asked. Nil for any other.
    static func narrowed(_ rule: String, as asked: String, in here: String) -> String? {
        guard let own = RuleText.condition(of: rule) else { return nil }
        let more = " & "
        if asked.hasPrefix(grouped(own) + more) {
            return grouped(here) + asked.dropFirst(grouped(own).count)
        }
        guard let span = leadingGroup(of: rule)?.span ?? wildcardHead(of: rule), here.hasPrefix(span) else {
            return nil
        }
        let rest = own.dropFirst(span.count)
        // `((a | b) & rest) & more` or `(a | b) & rest & more`.
        var body = asked[...], added = asked[asked.endIndex...]
        if asked.hasPrefix("(("), let group = group(opening: body) {
            added = body.dropFirst(group.count)
            body = group.dropFirst().dropLast()
        }
        let head = group(opening: body) ?? body.prefix { $0 != " " }
        let after = body.dropFirst(head.count)
        guard after.hasPrefix(rest) else { return nil }
        let further = String(after.dropFirst(rest.count) + added)
        guard further.isEmpty || further.hasPrefix(more), takes(head, of: span, in: rule) else { return nil }
        let narrowed = head + here.dropFirst(span.count)
        return further.isEmpty ? String(narrowed) : grouped(String(narrowed)) + further
    }

    static func narrowed(_ rule: [String], by conditions: [String]) -> [String] {
        guard !conditions.isEmpty, let own = RuleText.condition(of: rule[0]) else { return rule }
        let condition = ([grouped(own)] + conditions).joined(separator: " & ")
        return ["\(condition)\(rule[0].dropFirst(own.count))"] + rule.dropFirst()
    }

    /// The rule without some of its alternatives, or without some values of its family. Nil where none
    /// is left.
    static func without(_ pairs: [String], _ rule: [String]) -> [String]? {
        guard let own = RuleText.condition(of: rule[0]) else { return rule }
        if wildcardHead(of: own) != nil { return narrowed(rule, by: pairs.compactMap(RuleCondition.without)) }
        return without(pairs.compactMap(RuleCondition.quoted), of: own[...])
            .map { [$0 + rule[0].dropFirst(own.count)] + rule.dropFirst() }
    }

    private static func takes(_ head: Substring, of span: String, in rule: String) -> Bool {
        let taken = head.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
            .split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let pairs = leadingGroup(of: rule)?.pairs else {
            return taken.allSatisfy { $0.hasPrefix(span.dropLast()) }
        }
        return taken.allSatisfy(pairs.contains)
    }

    private static func without(_ pairs: [String], of condition: Substring) -> String? {
        let group = group(opening: condition), inner = group.map { $0.dropFirst().dropLast() }
        if let group, let inner, inner.contains("(") {
            return without(pairs, of: inner).map { "(" + $0 + ")" + condition.dropFirst(group.count) }
        }
        let first = condition.range(of: " & ").map { condition[..<$0.lowerBound] } ?? condition
        let head = group ?? (condition.contains("|") ? condition : first)
        let all = (inner ?? head).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        let left = all.filter { !pairs.contains($0) }
        guard left.count < all.count else { return String(condition) }
        return left.isEmpty ? nil : "(" + left.joined(separator: " | ") + ")" + condition.dropFirst(head.count)
    }

    /// The group that a condition starts with, brackets and all.
    private static func group(opening condition: Substring) -> Substring? {
        guard condition.hasPrefix("(") else { return nil }
        var depth = 0
        for at in condition.indices {
            if condition[at] == "(" { depth += 1 }
            if condition[at] == ")" { depth -= 1 }
            if depth == 0 { return condition[...at] }
        }
        return nil
    }

    /// `&` binds closer than `|`.
    private static func grouped(_ condition: String) -> String {
        condition.contains("|") ? "(\(condition))" : condition
    }
}
