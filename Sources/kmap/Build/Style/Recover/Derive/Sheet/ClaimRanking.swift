import Foundation

enum ClaimRanking {
    /// The codes seen as close as any, the strongest first. After them the bare ones for what no
    /// picture is claimed for.
    static func seenClosest(_ claims: [Int: CodeClaim], bare: Set<Int> = []) -> [CodeClaim] {
        let looks = ClaimEvidence.looks(claims, bare: bare), pictured = Set(looks.values.flatMap(\.tags.keys))
        let others = claims.values.filter { looks[$0.type] == nil && pictured.isDisjoint(with: $0.tags.keys) }
        let finest = looks.values.compactMap { $0.resolutions.keys.max() }.max()
        return [Array(looks.values), others].flatMap { claims in
            claims.filter { $0.resolutions.keys.max() == finest || $0.resolutions.isEmpty }.sorted(
                by: ClaimEvidence.isStronger
            )
        }
    }

    /// The strongest of the closest, and those over the same objects.
    static func alikeClosest(_ claims: [Int: CodeClaim]) -> [Int: CodeClaim] {
        guard let closest = seenClosest(claims).first else { return claims }
        return claims.filter { $0.key == closest.type || DeriveThresholds.paintsTheSame($0.value.ids, closest.ids) }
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
        let looks = ClaimEvidence.looks(claims, bare: bare)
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
            .sorted(by: ClaimEvidence.isStronger)
        byType = byType.filter { !zoomedOut($0.value) }
        let left = claims.values.filter { looks[$0.type] == nil }
        if isRoad, let base = left.min(by: ClaimEvidence.isStronger) {
            byType[base.type] = base
        }
        return (byType.values.sorted(by: ClaimEvidence.isStronger), overview)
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
}
