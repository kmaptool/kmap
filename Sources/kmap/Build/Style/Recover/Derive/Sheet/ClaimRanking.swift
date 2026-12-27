import Foundation

enum ClaimRanking {
    /// Merged per code: a rule reached from 2 meanings would otherwise be a layer of itself.
    static func claimsByCode(_ entry: ClaimedRule) -> [Int: CodeClaim] {
        var byType: [Int: CodeClaim] = [:]
        for claim in entry.codes {
            if var held = byType[claim.type] {
                held.weight += claim.weight
                held.ids.formUnion(claim.ids)
                held.tags.merge(claim.tags, uniquingKeysWith: +)
                held.resolutions.merge(claim.resolutions, uniquingKeysWith: +)
                byType[claim.type] = held
            } else {
                byType[claim.type] = claim
            }
        }
        for (type, held) in byType {
            byType[type] = (
                held.type, held.weight, held.ids, held.tags,
                DeriveThresholds.steadyZooms(held.resolutions)
            )
        }
        return byType
    }

    /// The claims of the codes that drew the objects of the rule, by how many: a wood of
    /// needles is not told by all woods. All of them where too few were seen.
    /// - Parameter isOwn: whether these are its objects, or all of its number. Those without the strongest
    ///   claim are of another rule with the number.
    static func told(
        _ claims: [Int: CodeClaim],
        by drawn: [Int: ZoomTally],
        isOwn: Bool = true
    ) -> [Int: CodeClaim] {
        if !isOwn, let strongest = claims.values.min(by: isStronger), drawn[strongest.type] == nil { return claims }
        let told = claims.compactMapValues { claim -> CodeClaim? in
            drawn[claim.type].map {
                let zooms = $0.zooms.isEmpty ? claim.resolutions : DeriveThresholds.steadyZooms($0.zooms)
                return (claim.type, $0.count, claim.ids, claim.tags, zooms)
            }
        }
        return told.isEmpty ? claims : told
    }

    /// The claims where the picture that the recovered style has for the number is among them. Else
    /// they are those of another number, as all waters are of the lakes: the picture is claimed, with
    /// what is drawn over the same objects.
    /// - Parameter drawn: of the objects of the rule. A picture of few of them is that of another rule
    ///   with the number.
    static func led(
        by picture: CodeClaim?,
        _ claims: [Int: CodeClaim],
        among drawn: [Int: ZoomTally] = [:]
    ) -> [Int: CodeClaim] {
        guard let picture, claims[picture.type] == nil,
            Double(drawn[picture.type]?.count ?? 0)
                >= DeriveThresholds.sameElements * Double(drawn.values.map(\.count).max() ?? 0)
        else { return claims }
        return claims.filter { DeriveThresholds.paintsTheSame($0.value.ids, picture.ids) }
            .merging([picture.type: picture]) { $1 }
    }

    /// The claims without the closest zooms, where nothing of the rule is drawn: a code seen there is
    /// that of a neighbour, unless it is the picture of the recovered style.
    static func furtherOut(
        _ claims: [Int: CodeClaim],
        than closest: Set<Int>,
        picture: Int?
    ) -> [Int: CodeClaim] {
        claims.compactMapValues { claim in
            let zooms = claim.resolutions.filter { !closest.contains($0.key) }
            guard !zooms.isEmpty, claim.type == picture || zooms.count == claim.resolutions.count else { return nil }
            return (claim.type, claim.weight, claim.ids, claim.tags, zooms)
        }
    }

    /// Whether a code is drawn at these zooms, or it is not known where.
    static func isSeen(_ claims: [Int: CodeClaim], at zooms: Set<Int>) -> Bool {
        claims.values.contains { $0.resolutions.isEmpty || !zooms.isDisjoint(with: $0.resolutions.keys) }
    }

    /// The claims of a family rule, and those for some of its kinds alone: all where no code draws most
    /// of it, else the codes that do not and are seen only further out. A code of 1 kind among others that
    /// are drawn is of that kind, however common.
    /// - Parameter kinds: how many objects of each kind are drawn.
    static func shared(_ claims: [Int: CodeClaim], among kinds: [String: Int]) -> FamilyClaims {
        let all = kinds.values.reduce(0, +)
        func isOfFew(_ claim: CodeClaim) -> Bool {
            if Double(claim.weight) < DeriveThresholds.sameElements * Double(all) { return true }
            let own = claim.tags.keys.filter { kinds[$0] != nil }
            return own.count == 1 && all - own.reduce(0) { $0 + (kinds[$1] ?? 0) } >= DeriveThresholds.fewestWitnesses
        }
        let few = claims.filter { isOfFew($0.value) }
        let closest = Set(seenClosest(claims).map(\.type))
        let apart = few.count == claims.count ? few : few.filter { !closest.contains($0.key) }
        var byCodes: [Set<Int>: [String]] = [:]
        for kind in Set(apart.values.flatMap(\.tags.keys)).intersection(kinds.keys).sorted() {
            let codes = Set(claims.filter { $0.value.tags[kind] != nil }.keys)
            if codes.isSubset(of: apart.keys) { byCodes[codes, default: []].append(kind) }
        }
        guard !byCodes.isEmpty else { return FamilyClaims(whole: claims) }
        var shared = FamilyClaims(whole: claims.filter { apart[$0.key] == nil })
        for (codes, kinds) in byCodes.sorted(by: { $0.value[0] < $1.value[0] }) {
            shared.own.append((kinds, claims.filter { codes.contains($0.key) }))
        }
        return shared
    }

    /// The codes seen as close as any, the strongest first. After them the bare ones for what no
    /// picture is claimed for.
    static func seenClosest(_ claims: [Int: CodeClaim], bare: Set<Int> = []) -> [CodeClaim] {
        let looks = looks(claims, bare: bare), pictured = Set(looks.values.flatMap(\.tags.keys))
        let others = claims.values.filter { looks[$0.type] == nil && pictured.isDisjoint(with: $0.tags.keys) }
        let finest = looks.values.compactMap { $0.resolutions.keys.max() }.max()
        return [Array(looks.values), others].flatMap { claims in
            claims.filter { $0.resolutions.keys.max() == finest || $0.resolutions.isEmpty }.sorted(by: isStronger)
        }
    }

    /// The strongest of the closest, and those over the same objects.
    static func alikeClosest(_ claims: [Int: CodeClaim]) -> [Int: CodeClaim] {
        guard let closest = seenClosest(claims).first else { return claims }
        return claims.filter { $0.key == closest.type || DeriveThresholds.paintsTheSame($0.value.ids, closest.ids) }
    }

    /// The claims at the zooms that are evidence of the rule. A code that draws few of the objects
    /// beside another code, at the closest zoom with both, is of few further out too. Not where it
    /// draws mostly objects it did not draw closer: then it is the look of all of them, and close
    /// up of none.
    /// - Parameters:
    ///   - bare: as in `rankedClaims`.
    ///   - drawn: what each code drew of the objects of the rule.
    static func telling(
        _ claims: [Int: CodeClaim],
        bare: Set<Int>,
        among drawn: [Int: ZoomTally]
    ) -> [Int: CodeClaim] {
        let looks = looks(claims, bare: bare), drawn = drawn.filter { looks[$0.key] != nil }
        let zooms = drawn.mapValues { Set(DeriveThresholds.steadyZooms($0.zooms).keys) }
        return claims.compactMapValues { claim in
            guard let seen = drawn[claim.type] else { return claim }
            func isOfFew(beside other: Int, at zoom: Int) -> Bool {
                guard let held = drawn[other], zooms[other]?.contains(zoom) == true else { return false }
                return !seen.sighting(at: zoom).isMost(beside: held.sighting(at: zoom))
            }
            let beside = drawn.keys.compactMap { other -> (code: Int, zoom: Int)? in
                guard other != claim.type, let zoom = zooms[claim.type]?.intersection(zooms[other] ?? []).max(),
                    isOfFew(beside: other, at: zoom)
                else { return nil }
                return (other, zoom)
            }
            guard let closest = beside.map(\.zoom).max() else { return claim }
            var ofFew = seen.sighting(at: closest)
            // Fewer are recognized further out: most of the zoom before are as good.
            var further: [Int: Int] = [:], before: Sighting?
            for (zoom, count) in claim.resolutions.sorted(by: { $0.key > $1.key }) where zoom < closest {
                let there = seen.sighting(at: zoom)
                if beside.contains(where: { isOfFew(beside: $0.code, at: zoom) }) {
                    (ofFew, before) = (there, nil)
                    continue
                }
                guard
                    (there - ofFew).isMost(beside: ofFew)
                        || before.map({ there.isMost(beside: $0) }) == true
                else { continue }
                further[zoom] = count
                before = there
            }
            let kept = further.isEmpty ? claim.resolutions.filter { $0.key >= closest } : further
            return kept.isEmpty ? nil : (claim.type, claim.weight, claim.ids, claim.tags, kept)
        }
    }

    /// - Parameters:
    ///   - bare: their codes without a picture. Beside one that has it such a code takes no zoom.
    ///   - isRoad: whether the strongest bare code stays, as a road is routed by it.
    ///   - drawn: what each code drew of the objects of the rule.
    static func rankedClaims(
        _ claims: [Int: CodeClaim],
        bare: Set<Int> = [],
        isRoad: Bool = false,
        drawn: [Int: ZoomTally] = [:],
        kind: MapElementKind = .line
    ) -> (ranked: [CodeClaim], overview: [CodeClaim]) {
        let looks = looks(claims, bare: bare)
        // 1 stroke per zoom, or a via ferrata would paint every path.
        var byType = ownedZooms(looks, drawn: drawn, kind: kind)
        // A thinner stroke for the overview gets a line of its own.
        let finest = byType.values.compactMap { $0.resolutions.keys.max() }.max()
        func zoomedOut(_ claim: CodeClaim) -> Bool {
            guard let finest, let highest = claim.resolutions.keys.max() else {
                return false
            }
            return highest < finest
        }
        let overview = byType.values.filter { zoomedOut($0) && $0.weight >= DeriveThresholds.fewestStroke }
            .sorted(by: isStronger)
        byType = byType.filter { !zoomedOut($0.value) }
        let left = claims.values.filter { looks[$0.type] == nil }
        if isRoad, let base = left.min(by: isStronger) {
            byType[base.type] = base
        }
        return (byType.values.sorted(by: isStronger), overview)
    }

    static func ladder(
        over line: DefaultRuleLine,
        base: CodeClaim,
        overview: [CodeClaim],
        layers: [CodeClaim],
        known: SheetLadders
    ) -> [SheetStroke] {
        let ladderKnown = !overview.isEmpty
        var ladder: [SheetStroke] = []
        // Never a road's own code: mkgmap would read 1 way as both routable and not.
        for stroke in overview where !line.isRoad || !line.emits(stroke.type) {
            ladder.append((stroke.type, stroke.resolutions))
        }
        for layer in layers {
            ladder.append((layer.type, ladderKnown ? layer.resolutions : [:]))
        }
        // Too few objects tell what is over it: it takes the paint of the others on its code.
        guard ladder.isEmpty, base.weight < DeriveThresholds.fewestOutright else { return ladder }
        return known.strokes(over: base.type, in: line.file).filter {
            !line.emits($0.type) && $0.type != base.type && !GarminStandard.routable($0.type)
        }
    }

    /// Per code, the zooms it owns or shares as a layer. 2 codes are compared at the closest zoom that both
    /// are seen at, as few objects are recognized further out, and lines by length where it is known, as
    /// streets are many and short.
    static func ownedZooms(
        _ byType: [Int: CodeClaim],
        drawn: [Int: ZoomTally] = [:],
        kind: MapElementKind = .line
    ) -> [Int: CodeClaim] {
        guard byType.count > 1 else { return byType }
        let isMeasured =
            kind == .line && byType.keys.allSatisfy { drawn[$0]?.extents.values.contains { $0 > 0 } == true }
        /// How much of the objects the first draws beside the second.
        func share(_ claim: CodeClaim, of held: CodeClaim) -> Double {
            guard let zoom = claim.resolutions.keys.filter({ held.resolutions[$0] != nil }).max() else { return 0 }
            func amount(_ claim: CodeClaim) -> Double {
                isMeasured
                    ? drawn[claim.type]?.sighting(at: zoom).extent ?? 0 : Double(claim.resolutions[zoom] ?? 0)
            }
            return amount(claim) / max(amount(held), .leastNonzeroMagnitude)
        }
        // By type, so a tie goes the same way every run.
        let claims = byType.values.sorted { $0.type < $1.type }
        var owner: [Int: CodeClaim] = [:]  // by zoom
        for claim in claims {
            for zoom in claim.resolutions.keys {
                if let held = owner[zoom], share(claim, of: held) <= 1 { continue }
                owner[zoom] = claim
            }
        }
        // The owner of the zoom closer up stays while it is not of few.
        var closer: CodeClaim?
        for zoom in owner.keys.sorted(by: >) {
            if let last = closer, let best = owner[zoom], last.type != best.type, last.resolutions[zoom] != nil,
                let own = drawn[last.type]?.sighting(at: zoom), let other = drawn[best.type]?.sighting(at: zoom),
                own.isMost(beside: other)
            {
                owner[zoom] = last
            }
            closer = owner[zoom]
        }
        var out: [Int: CodeClaim] = [:]
        for claim in claims {
            let kept = claim.resolutions.filter { zoom, _ in
                guard let over = owner[zoom], over.type != claim.type else { return true }
                // A border runs along some rivers.
                return share(claim, of: over) >= DeriveThresholds.sameElements
                    && DeriveThresholds.paintsTheSame(claim.ids, over.ids)
            }
            guard !kept.isEmpty else { continue }
            out[claim.type] = (claim.type, claim.weight, claim.ids, claim.tags, kept)
        }
        return out.isEmpty ? byType : out
    }

    /// The pictures, or all the codes where most is drawn without one.
    private static func looks(_ claims: [Int: CodeClaim], bare: Set<Int>) -> [Int: CodeClaim] {
        let pictures = claims.filter { !bare.contains($0.key) }, plain = claims.filter { bare.contains($0.key) }
        let isPicture = TheirLook.isPicture(
            seen: Double(pictures.values.map(\.weight).max() ?? 0),
            bare: Double(plain.values.map(\.weight).max() ?? 0)
        )
        return isPicture ? pictures : claims
    }

    private static func isStronger(_ one: CodeClaim, _ other: CodeClaim) -> Bool {
        (one.weight, one.type) > (other.weight, other.type)
    }
}
