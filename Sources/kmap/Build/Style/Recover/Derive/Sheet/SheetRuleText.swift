import Foundation

/// Rule lines as the sheet writes them: split by claimant, pinned to zooms, closed and banded.
enum SheetRuleText {
    /// Closer than any zoom: mkgmap draws nothing there.
    private static let noZoom = "resolution \(GarminGrid.fullResolution + 1)"

    /// 1 rule per claiming code with its alternatives; the rest stay with the strongest. nil
    /// unless at least 2 codes split a leading group of bare pairs or a wildcard family.
    static func splitRule(
        _ line: DefaultRuleLine,
        ranked: [CodeClaim]
    ) -> [String]? {
        if RuleNarrowing.leadingGroup(of: line.text) == nil, RuleNarrowing.wildcardHead(of: line.text) != nil {
            return splitFamilyRule(line, ranked: ranked)
        }
        guard let (pairs, span) = RuleNarrowing.leadingGroup(of: line.text) else { return nil }
        var owner: [String: Int] = [:]
        for pair in pairs {
            var bestType: Int?
            var bestCount = DeriveThresholds.fewestWitnesses - 1
            for claim in ranked {
                let count = count(of: pair, in: claim.tags, besides: pairs)
                if count > bestCount {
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
        // The strongest claimant last, so the reading order stays. After a family no kind of it is read.
        func place(_ type: Int, _ taken: [String]) -> (Int, Int, Int) {
            (taken.filter { $0.hasSuffix("=*") }.count, taken.count, -type)
        }
        for (type, taken) in byOwner.sorted(by: { place($0.key, $0.value) < place($1.key, $1.value) }) {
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
        under strokes: [[String]]
    ) -> [String] {
        keeping(
            rule.continuation.map { [rule.text, $0] } ?? [rule.text],
            under: strokes
        )
    }

    static func keeping(_ rule: [String], under strokes: [[String]]) -> [String] {
        (strokes.joined() + rule).map { "+ " + $0 }
    }

    /// The closing line, pinned to the zooms its code owns, so the base code does not also draw
    /// under a stroke. A routable line is left alone.
    static func closing(
        _ lines: [String],
        of line: DefaultRuleLine,
        owning resolutions: [Int: Int],
        under strokes: [[String]]
    ) -> [String] {
        guard !strokes.isEmpty, !lines.isEmpty,
            !(line.text + (line.continuation ?? "")).contains("road_class="),
            var low = resolutions.keys.min(), var high = resolutions.keys.max()
        else { return lines }
        if let tops = bandTops(strokes), tops.allSatisfy({ $0 <= high }) { high = GarminGrid.fullResolution }
        var out = lines
        let last = out.count - 1
        if let own = out[last].firstCapture("resolution ([0-9]+)").flatMap({ Int($0) }) {
            // Unless a stroke is drawn further out: nothing would be between them.
            let furthest = strokes.compactMap { band(of: $0)?.low }.min() ?? own
            if furthest >= own { low = max(low, own) }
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
    ) -> [String] {
        let layered = line.layered(to: type)
        guard let low = resolutions.keys.min(),
            let high = resolutions.keys.max()
        else { return layered }
        return at(ZoomBand(low: low, high: toFinest ? GarminGrid.fullResolution : high).text, layered)
    }

    /// The zooms that a rule is drawn at.
    static func band(of rule: [String]) -> ZoomBand? {
        guard let line = rule.last else { return nil }
        return ZoomBand(of: line)
            ?? line.firstCapture("resolution ([0-9]+)").flatMap { Int($0) }
            .map { ZoomBand(low: $0, high: GarminGrid.fullResolution) }
    }

    static func pinned(_ rule: [String], to band: ZoomBand) -> [String] {
        at(band.high < GarminGrid.fullResolution ? band.text : "resolution \(band.low)", rule)
    }

    /// The rule of `line`, or a part of it, that draws nothing. A closed way goes on: mkgmap makes no
    /// area of one that a rule for lines ends.
    static func hidden(_ rule: [String], of line: DefaultRuleLine, _ kind: ElementKind) -> [String] {
        let endsLines = kind == .line && !line.goesOn
        return nowhere(RuleNarrowing.narrowed(rule, by: endsLines ? [RuleCondition.openWaysOnly] : []))
    }

    /// The rule that leaves its objects to the rules below too.
    static func goingOn(_ rule: [String]) -> [String] {
        guard let last = rule.last, let close = last.lastIndex(of: "]"), !last.contains(" continue") else {
            return rule
        }
        return rule.dropLast() + [last[..<close] + " continue" + last[close...]]
    }

    static func nowhere(_ rule: [String]) -> [String] { at(noZoom, rule) }

    static func isHidden(_ rule: [String]) -> Bool { rule.last?.contains(noZoom) == true }

    /// The entry of a rule that stays as it is.
    static func keptWhole(_ line: DefaultRuleLine) -> [String] {
        let rule = line.continuation.map { [line.text, $0] } ?? [line.text]
        return ["@@ \(line.file)"] + rule.map { "- " + $0 } + keeping(line, under: [])
    }

    /// An entry whose rules are drawn no closer than `highest`.
    static func ending(_ entry: [String], at highest: Int) -> [String] {
        entry.map { line in
            guard line.hasPrefix("+ "),
                let low = line.firstCapture("resolution ([0-9]+)").flatMap({ Int($0) })
            else { return line }
            let band = ZoomBand(low: min(low, highest), high: min(ZoomBand(of: line)?.high ?? highest, highest))
            return line.replacingOccurrences(of: "resolution [0-9-]+", with: band.text, options: .regularExpression)
        }
    }

    /// An entry whose rules are drawn from the closest zoom that their numbers are seen at.
    static func starting(_ entry: [String], by claims: [Int: CodeClaim]) -> [String] {
        entry.map { line in
            guard line.hasPrefix("+ "), var band = ZoomBand(of: line),
                let number = DefaultRuleLine(file: "", text: line)?.number,
                let closest = claims[number]?.resolutions.keys.max(), closest > band.high
            else { return line }
            band.high = closest
            return band.replacing(in: line)
        }
    }

    static func bandTops(_ strokes: [[String]]) -> [Int]? {
        var tops: [Int] = []
        for stroke in strokes {
            guard let top = stroke.last?.firstCapture("resolution [0-9]+-([0-9]+)").flatMap({ Int($0) }) else {
                return nil
            }
            tops.append(top)
        }
        return tops
    }

    /// How many objects an alternative has: a family those of its kinds that are no alternatives themselves.
    private static func count(of pair: String, in tags: [String: Int], besides pairs: [String]) -> Int {
        guard pair.hasSuffix("=*") else { return tags[pair] ?? 0 }
        return tags.filter { $0.key.hasPrefix(pair.dropLast()) && !pairs.contains($0.key) }.values.reduce(0, +)
    }

    private static func at(_ zooms: String, _ rule: [String]) -> [String] {
        rule.dropLast()
            + rule.suffix(1).map {
                $0.replacingOccurrences(of: "resolution [0-9-]+", with: zooms, options: .regularExpression)
            }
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
        let others = line.besides(dedicated.map(\.pair)) ?? line
        out.append(contentsOf: others.replacement(to: base.type).map { "+ \($0)" })
        return out
    }
}
