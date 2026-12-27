import Foundation

/// The download cost of cells from a source.
protocol SourceCosting: Sendable {
    /// Whether the cell is on disk.
    func holds(_ cell: DegreeCell) -> Bool
    /// Whether the source is known to have nothing for the cell.
    func hasNothing(for cell: DegreeCell) -> Bool
    func cost(of cells: [DegreeCell]) async -> SourceCost
}

extension SourceCosting {
    func hasNothing(for cell: DegreeCell) -> Bool { false }
}
