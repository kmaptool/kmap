import Foundation

struct ContourLimits: BuildStep {
    let context: BuildContext

    /// Nil if any outline is missing: a partial one would cut contours over real data.
    func outline() async -> GroundMask? {
        var outlines: [RegionOutline] = []
        for (region, outline) in zip(recipe.regions, await context.outlines.all()) {
            guard let outline else {
                log.warn(
                    "no outline for \(region.name) — contours will cover the whole"
                        + " rectangle, including ground outside the region"
                )
                return nil
            }
            outlines.append(outline)
        }
        guard let mask = GroundMask(of: outlines) else { return nil }
        log.append("contours will be cut to the region outline(s)")
        return mask
    }

    func water(of extracts: [URL], report: ProgressReport) async -> WaterBodies {
        // Off the cooperative pool: the scan blocks on every core.
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: scan(extracts, report: report))
            }
        }
    }

    /// A failed scan leaves the contours uncut over its water.
    private func scan(_ extracts: [URL], report: ProgressReport) -> WaterBodies {
        var water = WaterBodies()
        let course = ProgressCourse(weights: extracts.map { Double(FileTools.size(of: $0)) })
        for (index, extract) in extracts.enumerated() {
            do {
                water.add(
                    contentsOf: try WaterScan(
                        url: extract,
                        shouldStop: control.stopAsked,
                        progress: report.part(index, of: course)
                    )
                    .bodies()
                )
            } catch is CancellationError {
                break
            } catch {
                log.warn(
                    "could not read the water of \(extract.lastPathComponent)"
                        + " — contours will cross it: \(ErrorWords.of(error))"
                )
            }
        }
        if !water.isEmpty { log.append("contours will stop at \(water.rings.count) shoreline(s)") }
        return water
    }
}
