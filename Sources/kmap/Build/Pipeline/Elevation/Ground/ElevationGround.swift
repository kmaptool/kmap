import Foundation

/// Those of each region, never of the box around them all.
final class ElevationGround: Sendable {
    let regions: [Region]
    let coverage: BBox
    private let trimmed = Locked<[(lat: Int, lon: Int)]?>(nil)

    init(_ recipe: BuildRecipe) {
        regions = recipe.regions
        coverage = recipe.coverage
    }

    var cells: [(lat: Int, lon: Int)] { trimmed.withLock { $0 } ?? boxCells }

    var contourCells: [BBox] {
        let cells = ContourDegrees.of(regions, fallback: coverage)
        guard let kept = trimmed.withLock({ $0 }) else { return cells }
        // A trimmed cell has no elevation and traces nothing.
        let names = Set(kept.map { HGTName.of(lat: $0.lat, lon: $0.lon) })
        return cells.filter { names.contains(HGTName.of(lat: $0.minLat, lon: $0.minLon)) }
    }

    private var boxCells: [(lat: Int, lon: Int)] { ElevationFootprint.boxCells(of: regions, fallback: coverage) }

    /// A cell is kept within 0.1 deg of an outline. A region without one keeps all its cells.
    func trim(log: Log, shouldStop: @Sendable () -> Bool) async {
        guard trimmed.withLock({ $0 }) == nil else { return }
        let all = boxCells
        var perRegion: [(region: Region, rings: [RegionOutline.Ring]?)] = []
        for region in regions {
            let rings = await RegionOutline.rings(for: region)
            if rings == nil {
                log.warn("\(region.name): no outline — its elevation is not trimmed")
            }
            perRegion.append((region, rings))
        }
        guard !perRegion.isEmpty else { return }
        let kept = ElevationFootprint.trim(all, ringsPerRegion: perRegion, shouldStop: shouldStop)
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
