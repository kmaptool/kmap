import Foundation

/// Makes the tiles of a map in the cache agree at their edges: those of older versions, or of a
/// build cut short.
struct EdgeSettling<Source: DEMTileSource>: BuildStep {
    let context: BuildContext
    let source: Source

    func run(_ cells: [DegreeCell]) async throws {
        var record = HGTSeamRecord(in: source.cacheDirectory)
        let states = record.unknown(cells), unknown = cells.filter { states[$0] != nil }
        guard !unknown.isEmpty else { return }
        let found = try await unsettled(unknown)
        let settled = try source.seams.settle(found, of: cells) { try Task.checkCancellation() }
        report(settled.changed, settled.failed)
        // A tile that changed is looked at once more, and so are those around it.
        let agreeing = states.filter { !found.contains($0.key) }
        HGTFolderLock.holding(source.cacheDirectory) { record.add(agreeing) }
    }

    private func unsettled(_ cells: [DegreeCell]) async throws -> [DegreeCell] {
        let unsettled = Locked<[DegreeCell]>([]), seams = source.seams
        try await TaskLanes.run(cells.count, atOnce: Workers.besideIO) { index in
            if seams.isUnsettled(cells[index]) { unsettled.withLock { $0.append(cells[index]) } }
        }
        return unsettled.withLock { $0 }
    }

    private func report(_ changed: [DegreeCell], _ failed: [DegreeCell]) {
        if !changed.isEmpty {
            log.ok("\(changed.count) \(source.label) tile(s) in the cache: shared edges matched")
        }
        if !failed.isEmpty {
            log.warn(
                "\(failed.map(\.tileName).joined(separator: ", ")): could not be written — the shared edges differ"
            )
        }
    }
}
