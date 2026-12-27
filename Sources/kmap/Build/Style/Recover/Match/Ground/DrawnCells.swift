/// The places where the map draws elements of 1 kind close up. Not of the contours: dense ones pass by any
/// place, and tell of no object there.
struct DrawnCells {
    private var cells: CellSet
    /// How far the detail level is rounded.
    private var shifts: [Int] = []

    init(_ dump: ElementDump, _ kind: ElementKind) {
        let count = dump.elements.reduce(0) { $1.kind == kind ? $0 + Int($1.count) : $0 }
        cells = CellSet(of: dump.cells, capacity: count)
        for (at, element) in dump.elements.enumerated() {
            guard element.kind == kind, kind != .line || !StyleRecovery.isGenerated(kind, element.type)
            else { continue }
            let shift = GarminGrid.fullResolution - (dump.resolution(at) ?? GarminGrid.fullResolution)
            if !shifts.contains(shift) { shifts.append(shift) }
            for place in dump.chain(at).indices { cells.insert(at: place) }
        }
    }

    func holds(_ cell: UInt64) -> Bool {
        for shift in shifts where cells.contains(GarminGrid.onLattice(cell, shift: shift)) { return true }
        return false
    }
}
