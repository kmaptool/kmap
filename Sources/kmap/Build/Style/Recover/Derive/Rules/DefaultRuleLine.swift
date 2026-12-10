import Foundation

/// A rule of kmap's own files, as the sheet rewrites it.
struct DefaultRuleLine {
    let file: String
    let text: String
    /// For a rule over 2 lines, the type line after the condition. The substitution anchors on the
    /// condition; a bare type line is not unique.
    let continuation: String?

    private let typeRange: Range<String.Index>
    /// The code as a number, read once: `emits` is asked for every claim.
    private let number: Int?
    /// The condition's terms in the order they are written, read once; nil for a
    /// condition with alternatives, groups or a regular expression.
    private let terms: [DefaultRuleTerm]?

    init?(file: String, text: String, continuation: String? = nil) {
        let carrier = continuation ?? text
        guard let open = carrier.firstIndex(of: "["),
            let found = carrier.range(of: "0x", range: open..<carrier.endIndex)
        else { return nil }
        var end = found.upperBound
        while end < carrier.endIndex, carrier[end].isHexDigit {
            end = carrier.index(after: end)
        }
        self.file = file
        self.text = text
        self.continuation = continuation
        self.typeRange = found.lowerBound..<end
        number = Int(carrier[found.lowerBound..<end].dropFirst(2), radix: 16)
        let condition = RuleCondition.withoutActions(String(text.prefix { $0 != "[" }))
        terms =
            condition.contains(where: { "|()~".contains($0) })
            ? nil : condition.split(separator: "&").map { DefaultRuleTerm($0.trimmingCharacters(in: .whitespaces)) }
    }

    var isSplit: Bool { continuation != nil }

    private var carrier: String { continuation ?? text }

    /// The code as the numeric value it is, not as a spelling.
    var code: String {
        let raw = carrier[typeRange].dropFirst(2)
        return String(Int(raw, radix: 16) ?? -1, radix: 16)
    }

    func emits(_ type: Int) -> Bool { (number ?? -1) == type }

    /// Keeps the token's width: 0x0b00 stays 0x0b00. The sheet is compared as text.
    func rewritten(to type: Int) -> String {
        let width =
            carrier.distance(
                from: typeRange.lowerBound,
                to: typeRange.upperBound
            ) - 2
        let hex = String(type, radix: 16)
        let padded = String(repeating: "0", count: max(0, width - hex.count)) + hex
        return carrier.replacingCharacters(in: typeRange, with: "0x" + padded)
    }

    func replacement(to type: Int) -> [String] {
        isSplit ? [text, rewritten(to: type)] : [rewritten(to: type)]
    }

    /// The condition's alternatives of bare pairs and the text they occupy, in `(a=b | c=d) &
    /// rest` or bare `a=b | c=d`; nil for any other shape.
    func leadingGroup() -> (pairs: [String], span: String)? {
        let condition = text
        let cut =
            condition.firstIndex(of: "{") ?? condition.firstIndex(of: "[")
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
                    of: "^[a-z_:]+=[a-z_0-9]+$",
                    options: .regularExpression
                ) != nil
            else { return nil }
            pairs.append(pair)
        }
        guard pairs.count > 1 else { return nil }
        return (pairs, span)
    }

    /// The rule with `& building!=*` added; nil where the alternatives are not bracketed.
    func narrowedToOpenGround() -> [String]? {
        let cut = text.firstIndex(of: "{") ?? text.firstIndex(of: "[") ?? text.endIndex
        let condition = text[..<cut].trimmingCharacters(in: .whitespaces)
        guard !condition.isEmpty, !condition.contains(TagMeaning.buildingKey),
            !condition.contains("|") || leadingGroup() != nil
        else { return nil }
        let rest = text[cut...]
        let narrowed =
            condition + " & " + RuleCondition.openGroundOnly
            + (rest.isEmpty ? "" : " " + rest)
        return continuation.map { [narrowed, $0] } ?? [narrowed]
    }

    /// The head of a family condition, the `shop=*` of `shop=* & name=*`, or nil.
    func wildcardHead() -> String? {
        let head = text.prefix(while: { $0 != " " && $0 != "{" && $0 != "[" })
        return head.hasSuffix("=*") ? String(head) : nil
    }

    func replacementSplitting(
        group: [String],
        span: String,
        to type: Int
    ) -> [String] {
        var lines = replacement(to: type)
        guard !lines.isEmpty else { return lines }
        let narrowed = "(" + group.joined(separator: " | ") + ")"
        lines[0] = lines[0].replacingOccurrences(of: span, with: narrowed)
        return lines
    }

    /// The rule with its wildcard head narrowed to 1 pair and the type swapped: the dedicated rule
    /// a family claimant earns above the family.
    func replacementDedicating(pair: String, to type: Int) -> [String] {
        guard let head = wildcardHead(), let condition = RuleCondition.quoted(pair) else { return [] }
        var lines = replacement(to: type)
        guard !lines.isEmpty else { return lines }
        lines[0] = lines[0].replacingOccurrences(of: head, with: condition)
        return lines
    }

    /// An extra layer of the same rule: the foreign code, `continue` so the base line still
    /// fires, and no routing attributes, which belong to the base line alone.
    func layered(to type: Int) -> String {
        var line = rewritten(to: type)
        for attribute in ["road_class", "road_speed"] {
            while let mark = line.range(of: "\(attribute)=") {
                var end = mark.upperBound
                while end < line.endIndex, line[end] != " ", line[end] != "]" {
                    end = line.index(after: end)
                }
                var from = mark.lowerBound
                if from > line.startIndex, line[line.index(before: from)] == " " {
                    from = line.index(before: from)
                }
                line.removeSubrange(from..<end)
            }
        }
        guard !line.contains(" continue"), let close = line.lastIndex(of: "]") else {
            return line
        }
        line.insert(contentsOf: " continue", at: close)
        return line
    }

    /// Whether the rule's condition holds for these tags; nil where it is more than
    /// plain terms joined by `&`, or names a tag mkgmap makes itself.
    func holds(for tags: [String: String]) -> Bool? {
        guard let terms else { return nil }
        for term in terms {
            guard let held = term.holds(for: tags) else { return nil }
            if !held { return false }
        }
        return true
    }
}
