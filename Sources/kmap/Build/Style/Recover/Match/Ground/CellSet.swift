/// A set of cells of a list, as a table of their places by hash. Threads that read 1 `Set` wait for
/// each other.
struct CellSet {
    private let cells: [UInt64]
    /// From 1: a 0 is an empty slot.
    private var slots: [Int32]

    /// - Parameters:
    ///   - cells: as many as 32 bits count.
    ///   - capacity: how many of them are to be put in, at most.
    init(of cells: [UInt64], capacity: Int) {
        self.cells = cells
        slots = [Int32](repeating: 0, count: capacity + capacity / 2 + 1)
    }

    init(_ cells: [UInt64]) {
        self.init(of: cells, capacity: cells.count)
        cells.indices.forEach { insert(at: $0) }
    }

    mutating func insert(at place: Int) { slots[slot(of: cells[place])] = Int32(place + 1) }

    func contains(_ cell: UInt64) -> Bool { slots[slot(of: cell)] != 0 }

    /// Where the cell is, or would be.
    @inline(__always)
    private func slot(of cell: UInt64) -> Int {
        // The finalizer of splitmix64.
        var hash = (cell ^ (cell >> 30)) &* 0xBF58_476D_1CE4_E5B9
        hash = (hash ^ (hash >> 27)) &* 0x94D0_49BB_1331_11EB
        hash ^= hash >> 31
        var at = Int(truncatingIfNeeded: hash.multipliedFullWidth(by: UInt64(slots.count)).high)
        while slots[at] != 0, cells[Int(slots[at]) - 1] != cell { at = at + 1 == slots.count ? 0 : at + 1 }
        return at
    }
}
