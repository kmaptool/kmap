/// The outcome for the tiles of a source, in the order of the request.
struct TileArrivals {
    /// Downloaded here or by another kmap.
    var fetched: [DegreeCell] = []
    /// Cells the source does not have.
    var absent: [DegreeCell] = []
    /// Not given by the server, which gives others.
    var refused: [DegreeCell] = []
    /// Of a refused tile.
    var refusal: Error?
    /// Not requested, or without an answer.
    var unsettled: [DegreeCell] = []
    /// What ended the download early.
    var trouble: Error?

    /// - Parameter source: the name of the source.
    func unreached(of source: String) -> [UnreachedCells] {
        let groups: [([DegreeCell], UnreachedReason?)] = [
            (refused, refusal.map(UnreachedReason.refused)), (unsettled, trouble.map(UnreachedReason.cutShort)),
            (absent, absent.isEmpty ? nil : .unpublished)
        ]
        return groups.compactMap { cells, reason in
            reason.map { UnreachedCells(source: source, cells: cells, reason: $0) }
        }
    }
}
