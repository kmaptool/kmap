/// The ground that the map covers: the squares it has elements in. Off it there is no evidence of
/// what the map draws.
struct CoveredGround {
    /// About 2.4 km.
    private static let square: UInt64 = 10

    private let squares: Set<UInt64>

    init(_ dump: ElementDump) {
        squares = Set(
            dump.elements.lazy.map { CoarseLattice.quantize(dump.cells[Int($0.from)], shift: Self.square) }
        )
    }

    func holds(_ cell: UInt64) -> Bool { squares.contains(CoarseLattice.quantize(cell, shift: Self.square)) }
}
