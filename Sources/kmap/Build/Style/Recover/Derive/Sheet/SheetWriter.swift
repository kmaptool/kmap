import Foundation

struct SheetWriter {
    let claims: RuleClaims
    let witnessed: WitnessedRules
    let typDefined: [ElementKind: Set<Int>]
    let typ: TypSource?
    let witnesses: RuleWitnesses
    let ported: [PortedCode]
    let readings: [String: CodeReading]
    let undrawn: UndrawnRules
    /// The zooms of close up.
    let closest: Set<Int>
    let numbers: NumberLevels
    let areaPoints: AreaPoints
    let rules: DefaultRuleBook
    private(set) var claimed: [String: ClaimedRule]
    private var ladders = SheetLadders()

    init(
        claims: RuleClaims,
        witnessed: WitnessedRules,
        typDefined: [ElementKind: Set<Int>],
        typ: TypSource? = nil,
        witnesses: RuleWitnesses = RuleWitnesses(),
        ported: [PortedCode] = [],
        readings: [String: CodeReading] = [:],
        undrawn: UndrawnRules = UndrawnRules(),
        closest: Set<Int> = [],
        numbers: NumberLevels = NumberLevels(),
        areaPoints: AreaPoints = AreaPoints(),
        rules: DefaultRuleBook
    ) {
        let claims = claims.leavingOut(undrawn)
        self.claims = claims
        self.witnessed = witnessed
        self.typDefined = typDefined
        self.typ = typ
        self.witnesses = witnesses
        self.ported = ported
        self.readings = readings
        self.undrawn = undrawn
        self.closest = closest
        self.numbers = numbers
        self.areaPoints = areaPoints
        self.rules = rules
        claimed = claims.rules
    }

    mutating func write() -> [String] {
        // 2 passes: the first records how each code is painted, and the second paints a bare rule
        // alike, whatever the order of the rules.
        _ = claimedRuleSheet(known: SheetLadders())
        let learned = ladders
        var sheet = claimedRuleSheet(known: learned)
        sheet.append(contentsOf: narrowedSheet())
        sheet += AdditionSheet(
            claims: claims,
            claimed: claimed,
            areaPoints: areaPoints,
            numbers: numbers,
            exceptions: AdditionExceptions(readings: readings, sheet: SheetEntries(sheet)),
            readings: readings,
            rules: rules
        ).lines()
        let reached = ReachedRules(claimed: claimed, witnessed: witnessed)
        let paint = TheirPaint(typDefined: typDefined, verdicts: claims.verdicts)
        sheet += UnclaimedSheet(
            rules: rules,
            reached: reached,
            paint: paint,
            undrawn: undrawn,
            ported: ported
        ).lines(already: Self.rewritten(sheet))
        let roads = RoadNumberSheet(
            rules: rules,
            witnesses: witnesses,
            undrawn: undrawn,
            ladders: learned,
            paint: paint,
            typ: typ
        )
        sheet += roads.lines(already: Self.rewritten(sheet).union(claimed.values.flatMap(\.lines).map(\.text)))
        sheet += SilencedSheet(
            claims: claims,
            reached: reached,
            typDefined: typDefined,
            undrawn: undrawn,
            readings: readings,
            numbers: numbers,
            witnesses: witnesses,
            rules: rules
        ).lines(after: sheet, already: Self.rewritten(sheet))
        sheet += SiblingSheet(rules: rules, ladders: learned, undrawn: undrawn).lines(already: Self.rewritten(sheet))
        sheet = SheetZooms(rules: rules, numbers: numbers, witnesses: witnesses)
            .kept(in: sheet, already: Self.rewritten(sheet))
        sheet = LayerExceptions(rules: rules, readings: readings).added(to: sheet)
        sheet = LeftOutAlternatives(rules: rules, undrawn: undrawn).added(to: sheet)
        return roads.withoutSquares(in: sheet)
    }

    /// A rule is rewritten once: a second substitution finds no anchor.
    private static func rewritten(_ sheet: [String]) -> Set<String> {
        Set(sheet.filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) })
    }

    /// Per rule line the strongest claim keeps the routing and closes the rule; every other claim
    /// is a `continue` layer above it.
    private mutating func claimedRuleSheet(known: SheetLadders) -> [String] {
        var sheet: [String] = []
        for (_, entry) in claimed.sorted(by: { $0.key < $1.key }) {
            sheet.append(contentsOf: ruleSheet(entry, known: known))
        }
        return sheet
    }

    private mutating func ruleSheet(_ entry: ClaimedRule, known: SheetLadders) -> [String] {
        guard let line = entry.lines.first else { return [] }
        let picture = picture(of: line, entry.kind)
        let told = ClaimEvidence.told(
            ClaimEvidence.claimsByCode(entry),
            by: witnesses.of(line, entry.kind),
            isOwn: line.isRoad || !witnesses.own(line, entry.kind).isEmpty
        )
        var byType = ClaimEvidence.led(
            by: picture,
            line.isRoad ? routed(line, entry.kind, told) : told,
            among: witnesses.own(line, entry.kind)
        )
        if undrawn.isLeftOutClosest(line, entry.kind) {
            byType = ClaimEvidence.furtherOut(byType, than: closest, picture: picture?.type)
        }
        // Without evidence from its objects its pictures decide.
        let ends = undrawn.endsFurtherOut(line, entry.kind) ?? !ClaimEvidence.isSeen(byType, at: closest)
        let further = ends ? ClaimEvidence.furtherOut(byType, than: closest, picture: picture?.type) : [:]
        guard let highest = further.values.flatMap(\.resolutions.keys).max() else {
            let sheet = ruleSheet(line, entry.kind, byType, known: known)
            let kept = sheet.isEmpty ? SheetRuleText.keptWhole(line) : sheet
            // The zooms of a picture of other objects are not for a stroke.
            let telling = telling(line, entry.kind, byType)
            let starting = SheetRuleText.starting(kept, by: ClaimRanking.alikeClosest(telling))
            return starting == kept ? sheet : starting
        }
        let sheet = ruleSheet(line, entry.kind, further, known: known)
        guard sheet.isEmpty else { return SheetRuleText.ending(sheet, at: highest) }
        let kept = SheetRuleText.keptWhole(line), ending = SheetRuleText.ending(kept, at: highest)
        return ending == kept ? [] : ending
    }

    private mutating func ruleSheet(
        _ line: DefaultRuleLine,
        _ kind: ElementKind,
        _ byType: [Int: CodeClaim],
        known: SheetLadders
    ) -> [String] {
        if let own = familySheet(line, kind, byType, known: known) { return own }
        var sheet: [String] = []
        let bare = bare(byType, kind)
        let (ranked, overview) = ClaimRanking.rankedClaims(
            telling(line, kind, byType),
            bare: bare,
            isRoad: line.isRoad,
            drawn: witnesses.own(line, kind),
            kind: kind.onMap
        )
        // Of the codes over the same objects that of the rule closes it.
        let own = ranked.first { line.emits($0.type) && DeriveThresholds.paintsTheSame($0.ids, ranked[0].ids) }
        // A road is routed by a plain number.
        let routed = ranked.first {
            line.isRoad && GarminStandard.routable($0.type) && DeriveThresholds.paintsTheSame($0.ids, ranked[0].ids)
        }
        guard let base = own ?? routed ?? ranked.first ?? overview.first else { return [] }
        // Codes owning their own alternatives split the rule: gates and bollards each get their
        // icon. Those over the same objects are its layers.
        // A road is split by the codes left after the zooms are shared.
        let alike = line.isRoad ? ranked : ClaimRanking.seenClosest(byType, bare: bare)
        let apart = alike.filter {
            $0.type == alike[0].type || !DeriveThresholds.paintsTheSame($0.ids, alike[0].ids)
        }
        if !apart.isEmpty, let split = SheetRuleText.splitRule(line, ranked: apart) {
            sheet.append(contentsOf: split)
            return sheet
        }
        // Layers only over the same elements. Never the rule's own code: it would draw the stroke
        // twice. Over a bare road the strongest picture is its look.
        let shown = ranked.first { !bare.contains($0.type) } ?? base
        let layers = ranked.filter { $0.type != base.type }.reversed()
            .filter { $0.type == shown.type || DeriveThresholds.paintsTheSame($0.ids, shown.ids) }
            .filter { !line.emits($0.type) }
        // The rule's own code holds the line with nothing over it: the line stays unless a
        // zoomed-out stroke needs a line of its own.
        if line.emits(base.type), layers.isEmpty, overview.isEmpty {
            ladders.note(line, on: base.type, [], weight: base.weight)
            return []
        }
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
            return sheet + keeping(line, under: strokes, ladder, base)
        }
        // Garmin routes on plain types only: the extended stroke goes over a number of the road.
        if base.type >= 0x10000, line.isRoad {
            ladder.append((base.type, ladderKnown ? base.resolutions : [:]))
            let finest = (SheetRuleText.bandTops(strokes) ?? [Int.max]).allSatisfy {
                $0 <= base.resolutions.keys.max() ?? 0
            }
            strokes.append(
                ladderKnown
                    ? SheetRuleText.banded(line, to: base.type, resolutions: base.resolutions, toFinest: finest)
                    : line.layered(to: base.type)
            )
            return sheet + keeping(line, under: strokes, ladder, base)
        }
        ladders.note(line, on: base.type, ladder, weight: base.weight)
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

    private func telling(
        _ line: DefaultRuleLine,
        _ kind: ElementKind,
        _ claims: [Int: CodeClaim]
    ) -> [Int: CodeClaim] {
        ClaimEvidence.telling(claims, bare: bare(claims, kind), among: witnesses.own(line, kind))
    }

    /// The codes without a picture.
    private func bare(_ claims: [Int: CodeClaim], _ kind: ElementKind) -> Set<Int> {
        Set(claims.keys.filter { TheirLook(kind.onMap, $0, in: typ) != .picture })
    }

    /// A family rule takes the numbers that draw most of it. Others are for their own kinds: a number of
    /// churches is not that of all amenities. Nil where it takes all of them.
    private mutating func familySheet(
        _ line: DefaultRuleLine,
        _ kind: ElementKind,
        _ claims: [Int: CodeClaim],
        known: SheetLadders
    ) -> [String]? {
        guard !line.isRoad, let head = RuleNarrowing.wildcardHead(of: line.text), let number = line.number else {
            return nil
        }
        let shared = ClaimEvidence.shared(claims, among: undrawn.drawnKinds(of: line, kind))
        guard !shared.own.isEmpty else { return nil }
        var sheet: [String] = []
        for (kinds, claims) in shared.own {
            let rule = line.replacementSplitting(
                group: kinds.compactMap(RuleCondition.quoted),
                span: head,
                to: number
            )
            guard let line = DefaultRuleLine(file: line.file, rule: rule) else { continue }
            let own = ruleSheet(line, kind, claims, known: known).filter { $0.hasPrefix("+ ") }
            sheet += own.isEmpty ? SheetRuleText.keeping(line, under: []) : own
        }
        let others = line.besides(shared.own.flatMap(\.kinds)) ?? line
        let rest = shared.whole.isEmpty ? [] : ruleSheet(others, kind, shared.whole, known: known)
        return SheetRuleText.keptWhole(line).filter { !$0.hasPrefix("+ ") } + sheet
            + (rest.isEmpty ? SheetRuleText.keptWhole(others) : rest).filter { $0.hasPrefix("+ ") }
    }

    /// The claims of a road with the number of most of its objects: one for many roads is claimed by
    /// the commonest.
    private func routed(
        _ line: DefaultRuleLine,
        _ kind: ElementKind,
        _ claims: [Int: CodeClaim]
    ) -> [Int: CodeClaim] {
        let own = witnesses.own(line, kind)
        let most = own.filter { GarminStandard.routable($0.key) && $0.value.count >= DeriveThresholds.fewestOutright }
            .max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }
        guard let most, claims[most.key] == nil else { return claims }
        // Those over few of its objects are of another road. Zoomed out few are recognized.
        let finest = most.value.zooms.keys.max() ?? 0
        var told = ClaimEvidence.told(claims, by: own).filter {
            Double($0.value.weight) >= DeriveThresholds.sameElements * Double(most.value.count)
                || ($0.value.resolutions.keys.max() ?? finest) < finest
        }
        told[most.key] = (
            most.key, most.value.count, told.values.reduce(into: []) { $0.formUnion($1.ids) }, [:],
            DeriveThresholds.steadyZooms(most.value.zooms)
        )
        return told
    }

    /// Of the recovered style, unless their map draws it beside the number of the rule itself.
    private func picture(of line: DefaultRuleLine, _ kind: ElementKind) -> CodeClaim? {
        ported.first { $0.ours == line.number && $0.kind == kind.onMap && !claims.isBeside($0.theirs, line) }
            .flatMap { readings[DeriveKeys.code(kind, $0.theirs)]?.claim(on: line) }
    }

    /// The rule under strokes that are of no number for it: a road has that of most of its objects, unless
    /// it is on few beside the stroke. Else the rule keeps its own.
    private mutating func keeping(
        _ line: DefaultRuleLine,
        under strokes: [[String]],
        _ ladder: [SheetStroke],
        _ base: CodeClaim
    ) -> [String] {
        let drawn = witnesses.roadNumber(of: line, under: base.type)
        if let number = drawn ?? line.number { ladders.note(line, on: number, ladder, weight: base.weight) }
        return drawn.map { SheetRuleText.keeping(line.replacement(to: $0), under: strokes) }
            ?? SheetRuleText.keeping(line, under: strokes)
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
            claimed[slot] = ClaimedRule(kind: .area, lines: [line])
        }
        return sheet
    }
}
