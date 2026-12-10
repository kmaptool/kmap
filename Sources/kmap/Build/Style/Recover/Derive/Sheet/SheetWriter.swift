import Foundation

struct SheetWriter {
    let claims: RuleClaims
    let witnessedSlots: Set<String>
    let typDefined: [ElementKind: Set<Int>]
    let rules: DefaultRuleBook
    private(set) var claimed: [String: ClaimedRule]
    /// How each code came out painted, for the rules the evidence never reached.
    private(set) var ladders: [String: [SheetStroke]] = [:]

    init(
        claims: RuleClaims,
        witnessedSlots: Set<String>,
        typDefined: [ElementKind: Set<Int>],
        rules: DefaultRuleBook
    ) {
        self.claims = claims
        self.witnessedSlots = witnessedSlots
        self.typDefined = typDefined
        self.rules = rules
        claimed = claims.rules
    }

    mutating func write() -> [String] {
        // 2 passes: the first learns how each code came out painted, so the second can paint a
        // bare rule alike, whatever the rule order.
        _ = claimedRuleSheet(known: [:])
        let learned = ladders
        var sheet = claimedRuleSheet(known: learned)
        sheet.append(contentsOf: narrowedSheet())
        sheet.append(contentsOf: AdditionSheet(claims: claims, claimed: claimed, rules: rules).lines())
        sheet.append(
            contentsOf: SilencedSheet(
                claims: claims,
                claimed: claimed,
                witnessedSlots: witnessedSlots,
                typDefined: typDefined,
                rules: rules
            ).lines()
        )
        // A rule is rewritten once: a second substitution finds no anchor.
        let already = Set(sheet.filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) })
        sheet.append(contentsOf: SiblingSheet(rules: rules, ladders: ladders).lines(already: already))
        return sheet
    }

    /// Per rule line the strongest claim keeps the routing and closes the rule; every other claim
    /// is a `continue` layer above it.
    private mutating func claimedRuleSheet(known: [String: [SheetStroke]]) -> [String] {
        var sheet: [String] = []
        for (_, entry) in claimed.sorted(by: { $0.key < $1.key }) {
            sheet.append(contentsOf: ruleSheet(entry, known: known))
        }
        return sheet
    }

    private mutating func ruleSheet(_ entry: ClaimedRule, known: [String: [SheetStroke]]) -> [String] {
        var sheet: [String] = []
        let byType = ClaimRanking.claimsByCode(entry)
        guard let line = entry.lines.first else { return [] }
        let (ranked, overview) = ClaimRanking.rankedClaims(byType)
        guard let base = ranked.first ?? overview.first else { return [] }
        // Codes owning their own alternatives split the rule: gates and bollards each get their
        // icon.
        if ranked.count > 1, let split = SheetRuleText.splitRule(line, ranked: ranked) {
            sheet.append(contentsOf: split)
            return sheet
        }
        // Layers only over the same elements. A rule over 2 lines takes none, as a layer would
        // repeat the condition. Never the rule's own code: it would draw the stroke twice.
        let layers =
            line.isSplit
            ? []
            : ranked.dropFirst().reversed()
                .filter { DeriveThresholds.paintsTheSame($0.ids, base.ids) && !line.emits($0.type) }
        // The rule's own code holds the line with nothing over it: the line stays unless a
        // zoomed-out stroke needs a line of its own.
        if line.emits(base.type), layers.isEmpty, overview.isEmpty { return [] }
        sheet.append("@@ \(line.file)")
        sheet.append("- \(line.text)")
        // A rule over 2 lines is replaced over 2 lines, or mkgmap refuses the style with "Stack
        // size is 0".
        if let second = line.continuation { sheet.append("- \(second)") }
        let ladderKnown = !overview.isEmpty
        var ladder = ClaimRanking.ladder(over: line, base: base, overview: overview, layers: layers, known: known)
        var strokes = ladder.map { stroke in
            stroke.resolutions.isEmpty
                ? line.layered(to: stroke.type)
                : SheetRuleText.banded(line, to: stroke.type, resolutions: stroke.resolutions)
        }
        if ranked.isEmpty {
            remember(line.file, line.code, ladder)
            sheet.append(contentsOf: SheetRuleText.keeping(line, under: strokes))
            return sheet
        }
        // Garmin routes on plain types only: the routable line stays and the extended stroke goes
        // over it.
        if !line.isSplit, base.type >= 0x10000, line.text.contains("road_class=") {
            ladder.append((base.type, ladderKnown ? base.resolutions : [:]))
            let finest = (SheetRuleText.bandTops(strokes) ?? [Int.max]).allSatisfy {
                $0 <= base.resolutions.keys.max() ?? 0
            }
            strokes.append(
                ladderKnown
                    ? SheetRuleText.banded(line, to: base.type, resolutions: base.resolutions, toFinest: finest)
                    : line.layered(to: base.type)
            )
            remember(line.file, line.code, ladder)
            sheet.append(contentsOf: SheetRuleText.keeping(line, under: strokes))
            return sheet
        }
        remember(line.file, String(base.type, radix: 16), ladder)
        sheet.append(
            contentsOf: SheetRuleText.keeping(
                SheetRuleText.closing(
                    line.replacement(to: base.type),
                    of: line,
                    owning: base.resolutions,
                    under: strokes
                ),
                under: strokes
            )
        )
        return sheet
    }

    /// Notes how a code came out painted; where 2 rules disagree, the one with more strokes wins.
    private mutating func remember(_ file: String, _ code: String, _ strokes: [SheetStroke]) {
        guard !strokes.isEmpty else { return }
        let key = file + ":" + code
        if ladders[key] == nil || ladders[key]!.count < strokes.count {
            ladders[key] = strokes
        }
    }

    private mutating func narrowedSheet() -> [String] {
        var sheet: [String] = []
        for (slot, line) in claims.narrowed.sorted(by: { $0.key < $1.key })
        where claimed[slot] == nil {
            guard let open = line.narrowedToOpenGround() else { continue }
            sheet.append("@@ \(line.file)")
            sheet.append("- \(line.text)")
            if let second = line.continuation { sheet.append("- \(second)") }
            sheet.append(contentsOf: open.map { "+ " + $0 })
            claimed[slot] = ClaimedRule(lines: [line])
        }
        return sheet
    }
}
