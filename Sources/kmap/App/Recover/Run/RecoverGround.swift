import Foundation

/// The regions whose OSM data a map needs and the cache lacks.
struct RecoverGround: Sendable {
    let img: URL
    let index: RegionIndex

    /// The region expected to settle the most remaining codes.
    /// - Parameter before: the previous reading. After a region that settled nothing, no other is
    ///   offered.
    func more(
        after report: RecoveryReport,
        since before: RecoveryRemainder?
    ) async -> (region: Region, codes: Int, size: Int64?)? {
        if let before, report.settled(of: before) == 0 { return nil }
        guard report.remainder != nil else { return nil }
        if index.regions.isEmpty { _ = try? await index.load() }
        guard let best = GroundChoice.worth(after: report, index: index) else { return nil }
        return (best.region, best.codes, await RegionFetch.size(of: best.region))
    }

    /// For a map that could not be read with the cached data.
    /// - Parameter isShort: there is data, but too little.
    func missing(over frame: BBox, isShort: Bool) async throws -> RecoverGroundAnswer {
        if index.regions.isEmpty { try await index.load() }
        let next = await GroundChoice(drawn: DrawnGround(of: img), index: index).next(asking: true)
        try Task.checkCancellation()
        if !next.picks.isEmpty { return .download(next.picks) }
        if isShort { return .takeAny }
        return .none(
            reason: next.reached
                ? t("the extracts kmap holds around this map do not cover what it draws (%@)", frame.display)
                : t("no region kmap can download overlaps this map (%@)", frame.display)
        )
    }
}
