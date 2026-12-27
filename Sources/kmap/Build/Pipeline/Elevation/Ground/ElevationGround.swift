import Foundation

/// Those of each region, never of the box around them all.
final class ElevationGround: Sendable {
    let regions: [Region]
    let coverage: BBox
    private let outlines: RegionOutlines
    private let trimmed = Locked<[DegreeCell]?>(nil)

    init(_ context: BuildContext) {
        outlines = context.outlines
        regions = context.recipe.regions
        coverage = context.recipe.coverage
    }

    var cells: [DegreeCell] { trimmed.withLock { $0 } ?? boxCells }

    var contourCells: [BBox] {
        let cells = ContourDegrees.of(regions, fallback: coverage)
        guard let kept = trimmed.withLock({ $0 }) else { return cells }
        // A trimmed cell has no elevation and traces nothing.
        let traced = Set(kept)
        return cells.filter { traced.contains(DegreeCell(holding: $0.minLat, $0.minLon)) }
    }

    private var boxCells: [DegreeCell] { ElevationFootprint.boxCells(of: regions, fallback: coverage) }

    /// A cell is kept within 0.1 deg of an outline. A region without one keeps all its cells.
    func trim(log: Log, shouldStop: @Sendable () -> Bool) async {
        guard trimmed.withLock({ $0 }) == nil else { return }
        let all = boxCells
        let perRegion = Array(zip(regions, await outlines.all()))
        for (region, outline) in perRegion where outline == nil {
            log.warn("\(region.name): no outline — its elevation is not trimmed")
        }
        guard !perRegion.isEmpty else { return }
        let kept = ElevationFootprint.trim(all, to: perRegion, shouldStop: shouldStop)
        guard !shouldStop() else { return }
        if kept.count < all.count {
            log.ok(
                "outline trim: \(all.count) cell(s) → \(kept.count), "
                    + "\(all.count - kept.count) fully outside the region"
            )
        }
        trimmed.withLock { $0 = kept }
    }
}
