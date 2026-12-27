import Foundation

/// Silences rules the palette does not paint, or a receiver would draw as it pleases. A rule that
/// ends the way of the object deletes its tag instead, so nothing below draws it.
struct PaletteFilter {
    /// Drawn by the build, or by the receiver, as the settlements are.
    private static let exempt: [MapElementKind: Set<Int>] = [
        // Contours, and a via ferrata, which `FerrataAsPath` sees to.
        .line: ContourLines.codes.union([FerrataRules.plainCode]),
        .polygon: [0x27, 0x32, 0x4a, 0x4b],
        .point: GarminStandard.cityTypes
    ]

    let palette: TypSource
    /// Aimed at by hand, and painted later.
    var chosen: [MapElementKind: Set<Int>] = [:]

    /// - Returns: the rules silenced, and the unpainted numbers of those that could not be.
    @discardableResult
    func apply(to files: RuleFiles, log: Log) throws -> (quieted: Int, left: [MapElementKind: Set<Int>]) {
        var quieted = 0
        var left: [MapElementKind: Set<Int>] = [:]
        for kind in MapElementKind.allCases {
            let painted = palette.drawn(kind)
            guard !painted.isEmpty else { continue }
            let kept = painted.union(Self.exempt[kind] ?? []).union(chosen[kind] ?? [])
            try files.amend(kind.ruleFile) { text in
                let result = filtered(text, kind: kind, kept: kept)
                text = result.text
                quieted += result.quieted
                left[kind] = result.left
                return result.quieted > 0
            }
        }
        if quieted > 0 {
            log.append(
                "\(quieted) rule(s) draw nothing — this palette paints no picture"
                    + " for the number they emit"
            )
        }
        return (quieted, left)
    }

    /// By rule, not by line: mkgmap writes a long condition over several.
    private func filtered(
        _ text: String,
        kind: MapElementKind,
        kept: Set<Int>
    ) -> (text: String, quieted: Int, left: Set<Int>) {
        var out: [String] = []
        var rule: [String] = []
        var quieted = 0
        var left: Set<Int> = [], drawn: Set<Int> = []
        for line in text.components(separatedBy: "\n") {
            if Self.startsRule(line, after: rule) {
                out += rule
                rule = []
            }
            rule.append(line)
            guard let code = RuleText.code(of: line, kind: kind) else {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix("#") {
                    out += rule
                    rule = []
                }
                continue
            }
            if kept.contains(code) || Self.isRoadOrMark(rule) {
                out += rule
                drawn.insert(code)
            } else if let quiet = Self.quieted(rule, isLine: kind == .line) {
                out += quiet
                quieted += 1
            } else {
                out += rule
                left.insert(code)
            }
            rule = []
        }
        return ((out + rule).joined(separator: "\n"), quieted, left.subtracting(drawn))
    }

    /// A rule of actions alone, as a hidden one, ends with them.
    private static func startsRule(_ line: String, after rule: [String]) -> Bool {
        guard let last = rule.last.map({ RuleText.withoutComment($0).trimmingCharacters(in: .whitespaces) }),
            last.hasSuffix("}"), let first = line.first(where: { !$0.isWhitespace })
        else { return false }
        return !"{[&|);".contains(first)
    }

    /// The build paints its marks after this.
    private static func isRoadOrMark(_ rule: [String]) -> Bool {
        rule.contains { $0.contains("road_class=") || MapMark.isDrawn(by: $0) }
    }

    /// A layer goes. One that acts on the object itself, as `set kmap:zone_edge=yes`, keeps its
    /// actions. Nil where the rule cannot be silenced.
    private static func quieted(_ rule: [String], isLine: Bool) -> [String]? {
        guard let typed = TypeRuleReader.rules(in: rule.joined(separator: "\n")).last, typed.goesOn else {
            return ended(rule, isLine: isLine)
        }
        guard !typed.changesACopy, typed.raw.contains("{") else { return [] }
        return rule.dropLast() + [head(of: rule)]
    }

    /// With `delete` in place of the type. Nil where no key can be deleted: alternatives of
    /// several keys, and any among lines, as another rule can route by it.
    private static func ended(_ rule: [String], isLine: Bool) -> [String]? {
        let condition = rule.joined(separator: " ").components(separatedBy: "[0x")[0]
        let keys = Set(condition.allMatches("[a-z_:]+=").map { String($0.dropLast()) })
        guard !keys.isEmpty, keys.count <= 3, !condition.contains("!="), !condition.contains("~"),
            !condition.contains("|") || (keys.count == 1 && !isLine)
        else { return nil }
        let deletes = keys.sorted().map { "delete \($0)" }.joined(separator: "; ")
        let head = head(of: rule)
        guard let brace = head.lastIndex(of: "}") else { return rule.dropLast() + [head + " {" + deletes + "}"] }
        return rule.dropLast() + [head[..<brace] + "; " + deletes + "}"]
    }

    /// The last line up to its type.
    private static func head(of rule: [String]) -> String {
        var head = Substring((rule.last ?? "").components(separatedBy: "[0x")[0])
        while let last = head.last, last == " " || last == "\t" { head.removeLast() }
        return String(head)
    }
}
