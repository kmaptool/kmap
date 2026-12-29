import Foundation

/// A rule of kmap's own files, as the sheet rewrites it.
struct DefaultRuleLine {
    let file: String
    let text: String
    /// For a rule over 2 lines, the type line after the condition. The substitution anchors on the
    /// condition; a bare type line is not unique.
    let continuation: String?

    private let typeRange: Range<String.Index>
    /// The code as a number, read once, as `emits` runs for every claim.
    let number: Int?
    /// Read once. Nil for a condition kmap cannot read.
    private let condition: RuleExpression?

    init?(file: String, text: String, continuation: String? = nil) {
        let carrier = continuation ?? text
        guard let open = RuleText.typeStart(of: carrier),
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
        condition = RuleExpression(
            RuleCondition.withoutActions(String(text[..<(RuleText.typeStart(of: text) ?? text.endIndex)]))
        )
    }

    /// - Parameter rule: its line, or 2.
    init?(file: String, rule: [String]) {
        guard let text = rule.first else { return nil }
        self.init(file: file, text: text, continuation: rule.count > 1 ? rule[rule.count - 1] : nil)
    }

    var isSplit: Bool { continuation != nil }
    var isRoad: Bool { carrier.contains("road_class=") }
    var roadClass: Int? { tail.firstMatch(of: #/road_class=([0-9])/#).flatMap { Int($0.1) } }
    /// Whether the rules after it are read too.
    var goesOn: Bool { tail.contains("continue") }
    /// Whether they see what its actions did.
    var keepsActions: Bool { tail.contains("with_actions") }

    /// What it draws by its condition.
    var meanings: [String] { RuleCondition.leadingPairs(of: RuleText.condition(of: text) ?? text) }

    var isDrawnClosest: Bool { ZoomBand(of: carrier).map { $0.high >= GarminGrid.fullResolution } ?? true }

    private var carrier: String { continuation ?? text }
    private var tail: Substring { carrier[typeRange.upperBound...].prefix { $0 != "]" } }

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

    /// The rule with `& building!=*` added; nil where it has a condition on `building` itself.
    func narrowedToOpenGround() -> [String]? {
        guard let own = RuleText.condition(of: text), !own.contains(TagMeaning.buildingKey) else { return nil }
        return narrowed(by: [RuleCondition.openGroundOnly])
    }

    /// The rule with more conditions, each of which is to hold.
    func narrowed(by conditions: [String]) -> [String] {
        RuleNarrowing.narrowed(continuation.map { [text, $0] } ?? [text], by: conditions)
    }

    /// The rule below rules of its own for some of its kinds. After rules that go on it is read too, so
    /// it is without them. Nil where no kind is left.
    func besides(_ kinds: [String]) -> DefaultRuleLine? {
        guard goesOn else { return self }
        return RuleNarrowing.without(kinds, continuation.map { [text, $0] } ?? [text])
            .flatMap { DefaultRuleLine(file: file, rule: $0) }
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
        guard let head = RuleNarrowing.wildcardHead(of: text), let condition = RuleCondition.quoted(pair) else {
            return []
        }
        var lines = replacement(to: type)
        guard !lines.isEmpty else { return lines }
        lines[0] = lines[0].replacingOccurrences(of: head, with: condition)
        return lines
    }

    /// An extra layer of the same rule: the foreign code, `continue` so the base line still
    /// fires, and no routing attributes, which belong to the base line alone.
    func layered(to type: Int) -> [String] {
        let layer = layer(to: type)
        return isSplit ? [text, layer] : [layer]
    }

    /// Whether the condition holds for these tags; nil where it cannot be judged.
    func holds(for tags: [String: String], absent: AbsentTags = AbsentTags()) -> Bool? {
        condition?.holds(for: tags, absent: absent)
    }

    private func layer(to type: Int) -> String {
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
}
