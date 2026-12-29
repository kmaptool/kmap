import Foundation

/// Written beside the cache and moved in: existing means done, for a later build and another kmap.
struct HGTLanding: Sendable {
    let log: Log
    let seams: HGTSeams

    func land(_ cell: DegreeCell, from mosaic: ElevationMosaic) throws {
        let directory = seams.directory, destination = seams.file(of: cell)
        // Another kmap converted it meanwhile, and may have let its download go.
        guard !seams.grid.isWhole(destination) else {
            mosaic.release(cell)
            return
        }
        var draft = try draft(of: cell, from: mosaic)
        let filled = draft.fillMargin()
        if !filled.isEmpty {
            log.append("\(cell.tileName): edges filled — \(filled.map(\.rawValue).joined(separator: ", "))")
        }
        let making = ElevationPart(of: destination)
        defer { FileTools.removeIfPresent(making.url) }
        try making.write(draft.tile)
        try HGTFolderLock.holding(directory) { try place(&draft, of: cell, from: making, at: destination) }
    }

    private func draft(of cell: DegreeCell, from mosaic: ElevationMosaic) throws -> HGTDraft {
        defer { mosaic.release(cell) }
        return try HGTConversion(mosaic: mosaic, grid: seams.grid).draft(cell)
    }

    private func place(
        _ draft: inout HGTDraft,
        of cell: DegreeCell,
        from making: ElevationPart,
        at destination: URL
    ) throws {
        let grid = draft.grid
        if grid.isWhole(destination) { return }
        if seams.join(&draft.tile, of: cell, lines: draft.margin.east) { try making.write(draft.tile) }
        try FileReplacement.refuseFolder(at: destination)
        FileTools.removeIfPresent(destination)
        // Where locks do not work, another kmap may have moved in the same tile meanwhile.
        do {
            try FileTools.move(making.url, to: destination)
        } catch {
            if !grid.isWhole(destination) { throw error }
            return
        }
        let shared = try seams.share(draft.tile, of: cell)
        if !shared.changed.isEmpty {
            let names = shared.changed.map(\.tileName).joined(separator: ", ")
            log.append("\(cell.tileName): edge shared with \(names) matched")
        }
        if !shared.failed.isEmpty {
            let names = shared.failed.map(\.tileName).joined(separator: ", ")
            log.warn(
                "\(names): could not be written — the edge shared with \(cell.tileName) stays unmatched until the next build"
            )
        }
    }
}
