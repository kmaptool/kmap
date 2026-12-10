import Foundation

/// Rule lines as the sheet writes them: split by claimant, pinned to zooms, closed and banded.
enum SheetRuleText {
    /// 1 rule per claiming code with its alternatives; the rest stay with the strongest. nil
    /// unless at least 2 codes split a leading group of bare pairs or a wildcard family.
    static func splitRule(
        _ line: DefaultRuleLine,
        ranked: [CodeClaim]
    ) -> [String]? {
        if line.leadingGroup() == nil, line.wildcardHead() != nil {
            return splitFamilyRule(line, ranked: ranked)
        }
        guard let (pairs, span) = line.leadingGroup() else { return nil }
        var owner: [String: Int] = [:]
        for pair in pairs {
            var bestType: Int?
            var bestCount = DeriveThresholds.fewestWitnesses - 1
            for claim in ranked {
                if let count = claim.tags[pair], count > bestCount {
                    bestCount = count
                    bestType = claim.type
                }
            }
            if let bestType { owner[pair] = bestType }
        }
        var byOwner: [Int: [String]] = [:]
        for pair in pairs {
            byOwner[owner[pair] ?? ranked[0].type, default: []].append(pair)
        }
        guard byOwner.count > 1 else { return nil }
        var out = ["@@ \(line.file)", "- \(line.text)"]
        if let second = line.continuation { out.append("- \(second)") }
        // The strongest claimant last, so the reading order stays.
        for (type, taken) in byOwner.sorted(by: {
            ($0.value.count, $1.key)
                < ($1.value.count, $0.key)
        }) {
            out.append(
                contentsOf: line.replacementSplitting(
                    group: taken,
                    span: span,
                    to: type
                ).map { "+ \($0)" }
            )
        }
        return out
    }

    /// The strokes, then the rule closing the chain: a stroke pinned to a band does not match
    /// outside it, and the closing rule stops the search as mkgmap's own rules do.
    static func keeping(
        _ rule: DefaultRuleLine,
        under strokes: [String]
    ) -> [String] {
        keeping(
            rule.continuation.map { [rule.text, $0] } ?? [rule.text],
            under: strokes
        )
    }

    static func keeping(_ rule: [String], under strokes: [String]) -> [String] {
        (strokes + rule).map { "+ " + $0 }
    }

    /// The closing line, pinned to the zooms its code owns, so the base code does not also draw
    /// under a stroke. A routable line is left alone.
    static func closing(
        _ lines: [String],
        of line: DefaultRuleLine,
        owning resolutions: [Int: Int],
        under strokes: [String]
    ) -> [String] {
        guard !strokes.isEmpty, !lines.isEmpty,
            !(line.text + (line.continuation ?? "")).contains("road_class="),
            var low = resolutions.keys.min(), var high = resolutions.keys.max()
        else { return lines }
        if let tops = bandTops(strokes), tops.allSatisfy({ $0 <= high }) { high = GarminGrid.fullResolution }
        var out = lines
        let last = out.count - 1
        if let own = out[last].firstCapture("resolution ([0-9]+)").flatMap({ Int($0) }) {
            low = max(low, own)
        }
        guard low <= high else { return lines }
        out[last] = out[last].replacingOccurrences(
            of: "resolution [0-9-]+",
            with: "resolution \(low)-\(high)",
            options: .regularExpression
        )
        return out
    }

    /// 1 stroke: the rule re-aimed to `type` and pinned to its band. Without recorded zooms it
    /// keeps the rule's resolution; `toFinest` runs the band to the finest zoom.
    static func banded(
        _ line: DefaultRuleLine,
        to type: Int,
        resolutions: [Int: Int],
        toFinest: Bool = false
    ) -> String {
        let layered = line.layered(to: type)
        guard let low = resolutions.keys.min(),
            let high = resolutions.keys.max()
        else { return layered }
        return layered.replacingOccurrences(
            of: "resolution [0-9-]+",
            with: "resolution \(low)-\(toFinest ? GarminGrid.fullResolution : high)",
            options: .regularExpression
        )
    }

    static func bandTops(_ strokes: [String]) -> [Int]? {
        var tops: [Int] = []
        for stroke in strokes {
            guard let top = stroke.firstCapture("resolution [0-9]+-([0-9]+)").flatMap({ Int($0) }) else { return nil }
            tops.append(top)
        }
        return tops
    }

    /// A family rule, `shop=* & name=*`, split by dedication: each claimant leading concrete tags
    /// gets a rule above it, and the family keeps the strongest claim.
    private static func splitFamilyRule(
        _ line: DefaultRuleLine,
        ranked: [CodeClaim]
    ) -> [String]? {
        guard let base = ranked.first else { return nil }
        var dedicated: [(pair: String, type: Int)] = []
        for claim in ranked.dropFirst() {
            for (tag, count) in claim.tags.sorted(by: { $0.key < $1.key })
            where count >= DeriveThresholds.fewestOutright
                && !ranked.contains(where: {
                    $0.type != claim.type
                        && ($0.tags[tag] ?? 0) > count
                })
            {
                dedicated.append((tag, claim.type))
            }
        }
        guard !dedicated.isEmpty else { return nil }
        var out = ["@@ \(line.file)", "- \(line.text)"]
        if let second = line.continuation { out.append("- \(second)") }
        for (pair, type) in dedicated {
            out.append(
                contentsOf: line.replacementDedicating(pair: pair, to: type)
                    .map { "+ \($0)" }
            )
        }
        out.append(contentsOf: line.replacement(to: base.type).map { "+ \($0)" })
        return out
    }
}
