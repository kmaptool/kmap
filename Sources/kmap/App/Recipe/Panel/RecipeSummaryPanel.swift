import Foundation

/// The panel beside the form: the regions, the cost, the output, the warnings and the help of the
/// selected row.
@MainActor
struct RecipeSummaryPanel {
    private static let mostRegions = 8

    let form: RecipeForm
    let regions: [Region]
    let sizes: ExtractSizes
    let cost: ElevationCostProbe

    private var recipe: BuildRecipe { form.recipe }

    func draw(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        s.vline(rect.x - 2, rect.y, rect.h, Glyph.v, Style(fg: theme.rule, bg: theme.appBg))
        var column = SummaryColumn(s: s, rect: rect, theme: theme, y: rect.y)
        if regions.count == 1 { drawRegion(regions[0], into: &column) } else { drawRegions(into: &column) }
        column.gap()
        column.caption(t("cost"))
        RecipeCostSummary(recipe: recipe, cost: cost, frame: ctx.frame).draw(into: &column)
        column.gap()
        column.caption(t("output folder"))
        column.line(recipe.outputFolder.free().lastPathComponent)
        column.line(PathText.display(recipe.outputDirectory), tone: theme.faint)
        column.gap()
        drawNotes(into: &column)
        drawSelected(into: &column)
    }

    private func drawRegion(_ region: Region, into column: inout SummaryColumn) {
        column.caption(t("region"))
        column.line(nameAndSize(region))
        column.line(region.id, tone: column.theme.faint)
        if region.bbox.isValid { column.line(region.bbox.display, tone: column.theme.dim) }
    }

    private func drawRegions(into column: inout SummaryColumn) {
        let faint = column.theme.faint
        column.caption(tn("%d region(s)", regions.count))
        for region in regions.prefix(Self.mostRegions) { column.line(nameAndSize(region)) }

        let known = regions.compactMap { sizes[$0] }
        let total = t("%@ in all", Fmt.bytes(known.reduce(0, +)) + (known.count < regions.count ? "+" : ""))
        if regions.count > Self.mostRegions {
            column.line(t("and %d more", regions.count - Self.mostRegions) + "  ·  " + total, tone: faint)
        } else if !known.isEmpty {
            column.line(total, tone: faint)
        }
        guard recipe.coverage.isValid else { return }
        column.line(recipe.coverage.display, tone: column.theme.dim)
        column.line(t("bounds around them all — the map itself covers only the regions themselves"), tone: faint)
    }

    private func nameAndSize(_ region: Region) -> String {
        region.name + (sizes[region].map { "  \(Fmt.bytes($0))" } ?? "")
    }

    private func drawNotes(into column: inout SummaryColumn) {
        let warn = column.theme.warn
        var notes: [(text: String, tone: Color)] = []
        if recipe.style.typURL == nil { notes.append((t("no TYP — the device picks the colours"), warn)) }
        if recipe.codePage == CodePage.westernEuropean, recipe.coverage.isValid,
            recipe.coverage.minLon > CodePage.cyrillicMeridian
        {
            notes.append((t("code page 1252 cannot hold Cyrillic — set 1251 if the names here are in it"), warn))
        }
        if recipe.repairsRoadsBlind {
            let note = t(
                "road ends are repaired without elevation data — a drop between them may go unseen. Turning the DEM layer on is recommended"
            )
            notes.append((note, warn))
        }
        if form.isModified {
            let note = t(
                "changed on this screen — the map is built with what is on it, and the profile is left as it was"
            )
            notes.append((note, column.theme.dim))
        }
        guard !notes.isEmpty else { return }
        column.caption(t("worth knowing"))
        for note in notes { column.line(note.text, tone: note.tone) }
        column.gap()
    }

    private func drawSelected(into column: inout SummaryColumn) {
        guard let field = form.selectedField else { return }
        let lines = RecipeFieldHelp(form: form, theme: column.theme).lines(field)
        guard !lines.isEmpty else { return }
        column.caption(field.label.lowercased())
        for line in lines { column.line(line.text, tone: line.tone) }
    }
}
