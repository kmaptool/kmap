import Foundation

/// Each piece of ground goes to 1 extract: a cached one, else the smallest over it.
struct GroundChoice {
    let drawn: DrawnGround
    let index: RegionIndex
    /// Read once: it opens every cached extract.
    let extracts: [RegionStance]

    init(drawn: DrawnGround, index: RegionIndex) {
        self.drawn = drawn
        self.index = index
        extracts = GroundShares(drawn: drawn).stances(of: Self.owners(in: index)).filter { $0.region.pbfURL != nil }
    }

    /// Extracts in the order ground is handed out: cached ones first, then the rest of the index,
    /// smallest first.
    static func owners(in index: RegionIndex) -> [Region] {
        let cached = CachedExtracts(index: index).grounds().map(\.ground)
        let held = Set(cached.map(\.id))
        return cached
            + index.regions.values
            .filter { $0.pbfURL != nil && !held.contains($0.id) }
            .map { (region: $0, area: $0.outlineArea) }
            .sorted { ($0.area, $0.region.id) < ($1.area, $1.region.id) }
            .map(\.region)
    }

    /// The region `--more` reads next: the one that may settle the most codes left.
    static func best(after report: RecoveryReport, index: RegionIndex) -> (region: Region, codes: Int)? {
        guard let left = report.remainder, !left.drawn.isEmpty, let drawn = report.drawn else { return nil }
        let candidates = GroundChoice(drawn: drawn, index: index).toRead().map(\.region).filter {
            !CachedExtracts.holds($0)
        }
        return left.bestRegion(among: Set(candidates.map(\.id)), owners: owners(in: index))
    }

    static func worth(after report: RecoveryReport, index: RegionIndex) -> (region: Region, codes: Int)? {
        guard let left = report.remainder, let best = best(after: report, index: index), left.isWorth(best.codes)
        else { return nil }
        return best
    }

    func toRead() -> [RegionStance] {
        extracts
            .filter { $0.isDrawnOn && $0.standsAlone }
            .sorted { ($0.share, $1.region.id) > ($1.share, $0.region.id) }
    }

    func toFetch() -> [RegionStance] {
        var held = GroundShares(drawn: drawn).share(
            on: CachedExtracts(index: index).holders(drawnOn: drawn).map(\.ground)
        )
        var out: [RegionStance] = []
        for candidate in toRead() where !CachedExtracts.holds(candidate.region) {
            guard held < StyleRecovery.leastShare else { break }
            out.append(candidate)
            held += candidate.share
        }
        return out
    }

    func toName() -> [RegionStance] {
        extracts
            .filter { $0.share > 0 }
            .sorted { ($0.share, $1.region.id) > ($1.share, $0.region.id) }
    }

    /// `reached`: whether any region holds any of the map.
    func next(asking: Bool) async -> (picks: [(region: Region, size: Int64?)], reached: Bool) {
        let named = toName()
        var regions = toFetch().map(\.region)
        // A cached one was read already and would be offered in a loop.
        if regions.isEmpty, asking, let other = named.first(where: { !CachedExtracts.holds($0.region) }) {
            regions = [other.region]
        }
        var picks: [(region: Region, size: Int64?)] = []
        for region in regions { picks.append((region, await RegionFetch.size(of: region))) }
        return (picks, !named.isEmpty)
    }
}
