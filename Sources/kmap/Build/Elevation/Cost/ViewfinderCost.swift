import Foundation

/// Of the archives the cells are in: a zone in an archive may have 60 tiles.
struct ViewfinderCost: SourceCosting {
    let source: ViewfinderDEM
    let sizes: DownloadSizes
    let index: @Sendable () async -> ViewfinderIndex?

    func holds(_ cell: DegreeCell) -> Bool { source.has(cell) }

    func cost(of cells: [DegreeCell]) async -> SourceCost {
        guard let index = await index() else {
            return SourceCost(
                note: t("the coverage map could not be read, so which archives this needs is not known")
            )
        }
        var archives: [URL] = []
        var published = Set<DegreeCell>()
        for cell in cells {
            let holding = index.archives(of: cell)
            guard let first = holding.first else { continue }
            published.insert(cell)
            // An archive brings all its tiles.
            if !holding.contains(where: archives.contains) { archives.append(first) }
        }
        guard !archives.isEmpty else {
            return SourceCost(size: .zero, note: t("no archive covers this ground"))
        }
        let size = await sizes.total(of: archives)
        return SourceCost(
            claimed: published,
            published: published.count,
            size: size,
            archives: archives.count,
            note: size == nil
                ? tn("%d archive(s) to fetch, of a size the server did not report", archives.count) : nil
        )
    }
}
