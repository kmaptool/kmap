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

    static func rankedClaims(
        _ claims: [Int: CodeClaim]
    ) -> (ranked: [CodeClaim], overview: [CodeClaim]) {
        var byType = claims
        // 1 stroke per zoom, or a via ferrata would paint every path.
        byType = ownedZooms(byType)
        // A thinner stroke for the overview gets a line of its own.
        let finest = byType.values.compactMap { $0.resolutions.keys.max() }.max()
        func zoomedOut(_ claim: CodeClaim) -> Bool {
            guard let finest, let highest = claim.resolutions.keys.max() else {
                return false
            }
            return highest < finest
        }
        byType = byType.filter { !zoomedOut($0.value) || $0.value.weight >= DeriveThresholds.fewestStroke }
        let overview = byType.values.filter(zoomedOut)
            .sorted { ($0.weight, $0.type) > ($1.weight, $1.type) }
        let overviewTypes = Set(overview.map(\.type))
        let ranked = byType.values.filter { !overviewTypes.contains($0.type) }
            .sorted { ($0.weight, $0.type) > ($1.weight, $1.type) }
        return (ranked, overview)
    }

    static func ladder(
        over line: DefaultRuleLine,
        base: CodeClaim,
        overview: [CodeClaim],
        layers: [CodeClaim],
        known: [String: [(type: Int, resolutions: [Int: Int])]]
    ) -> [(type: Int, resolutions: [Int: Int])] {
        let ladderKnown = !overview.isEmpty
        var ladder: [(type: Int, resolutions: [Int: Int])] = []
        // Never the rule's own code: mkgmap would read 1 way as both routable and not.
        for stroke in overview where !line.isSplit && !line.emits(stroke.type) {
            ladder.append((stroke.type, stroke.resolutions))
        }
        for layer in layers {
            ladder.append((layer.type, ladderKnown ? layer.resolutions : [:]))
        }
        // A bare rule takes the paint of the others on its code.
        if ladder.isEmpty, !line.isSplit,
            let known = known[line.file + ":" + String(base.type, radix: 16)]
        {
            ladder = known.filter {
                !line.emits($0.type) && $0.type != base.type && !GarminStandard.routable($0.type)
            }
        }
        return ladder
    }

    /// Per code, the zooms it owns or shares as a layer.
    static func ownedZooms(_ byType: [Int: CodeClaim]) -> [Int: CodeClaim] {
        guard byType.count > 1 else { return byType }
        var owner: [Int: Int] = [:]  // zoom -> code
        var best: [Int: Int] = [:]  // zoom -> that code's count there
        // By type, so a tie goes the same way every run.
        for claim in byType.values.sorted(by: { $0.type < $1.type }) {
            for (zoom, count) in claim.resolutions where count > (best[zoom] ?? 0) {
                best[zoom] = count
                owner[zoom] = claim.type
            }
        }
        var out: [Int: CodeClaim] = [:]
        for (type, claim) in byType {
            let kept = claim.resolutions.filter { zoom, _ in
                guard owner[zoom] != type else { return true }
                guard let over = owner[zoom], let held = byType[over] else { return false }
                return DeriveThresholds.paintsTheSame(claim.ids, held.ids)
            }
            guard !kept.isEmpty else { continue }
            out[type] = (claim.type, claim.weight, claim.ids, claim.tags, kept)
        }
        return out.isEmpty ? byType : out
    }
}
