import Foundation

/// Of the tiles of GEDTM30 under the cells, by the index of the file.
struct GEDTM30Cost: SourceCosting {
    let source: GEDTM30

    func holds(_ cell: DegreeCell) -> Bool { source.has(cell) }

    func hasNothing(for cell: DegreeCell) -> Bool { source.marks.has(cell) }

    func cost(of cells: [DegreeCell]) async -> SourceCost {
        do {
            let reader = RemoteFileReader(file: source.file, server: ServerRecord(), log: Log())
            let index = try await GEDTM30Index(reader)
            let needs = try cells.map { GEDTMCellNeed(cell: $0, tiles: try index.layout.tiles(under: $0)) }
            // Neighbours share the tiles on their edges.
            let spans = try await index.spans(of: Set(needs.flatMap(\.tiles)))
            // Tiles of 0 bytes are sea.
            let published = Set(
                needs.filter { $0.tiles.contains { spans[$0].map { $0.count > 0 } ?? false } }.map(\.cell)
            )
            guard !published.isEmpty else { return .nothing(left: cells.count) }
            let bytes = spans.values
                .filter { !source.chunks.has($0) }
                .reduce(Int64(0)) { $0 + Int64($1.count) }
            return SourceCost(
                claimed: published,
                published: published.count,
                size: DownloadSize(bytes: bytes, isExact: true, asked: 0)
            )
        } catch is GEDTM30Trouble {
            return .unreadable(cells.count)
        } catch {
            return .unmeasured(cells.count)
        }
    }
}
