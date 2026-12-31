import Foundation

/// The downloads of a recipe and its output files.
@MainActor
struct RecipeCostSummary {
    private static let largeDownload: Int64 = 2_000_000_000
    /// From this many cells a fine interval makes a large map.
    private static let manyCells = 60
    private static let fineInterval = 10

    let recipe: BuildRecipe
    let cost: ElevationCostProbe
    let frame: Int

    private var files: String {
        switch recipe.splitMode {
        case .fitCard: t("written as one file when it fits a FAT32 card, several when it does not")
        case .perRegion: t("one file per region, so a region can be left off the card")
        case .perCountry: t("one file per country, its regions gathered together")
        case .count(let count): tn("%d file(s) of equal weight, whatever that means for the card", count)
        }
    }

    func draw(into column: inout SummaryColumn) {
        let dim = column.theme.dim
        if recipe.needsElevationData { drawElevation(into: &column) }
        if recipe.format.writesCardFiles { column.line(files, tone: dim) }
        if recipe.format.writesGmap {
            column.line(
                t("a .gmap folder for BaseCamp as well, about the size of the tiles; the tiles are packed twice"),
                tone: dim
            )
        }
        if recipe.codePage == CodePage.cyrillic { column.line(t("code page 1251 — Cyrillic names"), tone: dim) }
    }

    private func drawElevation(into column: inout SummaryColumn) {
        let theme = column.theme
        if let error = recipe.elevationSourceError {
            column.line(error.localizedDescription, tone: theme.warn)
            return
        }
        if !cost.hasAnswered {
            let text = t("%@ working out what this costs to fetch", String(Widgets.spinner(frame)))
            column.line(text, tone: theme.faint)
        }
        // During an estimate the old ones are of other sources.
        let estimates = cost.isRunning ? [] : cost.estimates
        guard let first = estimates.first, let last = estimates.last else { return }
        let cached = last.held > 0 ? "  ·  " + t("%d already in the cache", last.held) : ""
        column.line(tn("elevation: %d cell(s) after the outline trim", first.cells) + cached, tone: theme.faint)
        for estimate in estimates {
            column.line(line(estimate), tone: (estimate.bytes ?? 0) > Self.largeDownload ? theme.warn : theme.dim)
        }
        if estimates.count(where: { ($0.bytes ?? 0) > 0 }) > 1 {
            let total = ElevationEstimate.total(of: estimates)
            column.line(
                t("%@ to download in all", Fmt.bytes(total.bytes) + (total.isWhole ? "" : "+")),
                tone: total.bytes > Self.largeDownload ? theme.warn : theme.faint
            )
        }
        if recipe.contours, recipe.contourInterval <= Self.fineInterval, first.cells > Self.manyCells {
            let text = t(
                "a %d m interval over this many tiles makes a large map and a long build",
                recipe.contourInterval
            )
            column.line(text, tone: theme.warn)
        }
    }

    /// The source, the size and how it was found.
    private func line(_ estimate: ElevationEstimate) -> String {
        var parts = [estimate.source]
        if estimate.wanted == 0 {
            parts.append(t("nothing to fetch — cached or already covered"))
        } else if let bytes = estimate.bytes, bytes > 0 {
            parts.append(t("about %@ to download", Fmt.bytes(bytes)))
            let archives = estimate.archives
            parts.append(archives > 0 ? tn("%d zone archive(s)", archives) : tn("%d tile(s)", estimate.published))
            let measured =
                estimate.exact ? t("every size asked") : tn("measured on %d tile(s)", estimate.sampled)
            parts.append(estimate.note ?? measured)
        } else {
            let unknown = tn("%d cell(s), unmeasured", estimate.wanted)
            parts.append(estimate.note ?? (estimate.bytes == nil ? unknown : t("nothing to fetch")))
        }
        return parts.joined(separator: "  ·  ")
    }
}
