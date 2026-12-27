import Foundation

struct CoarseLattice {
    /// Map units shifted right by this: about 76 m, finer than the drawing and coarser than its
    /// simplification.
    static let latticeShift: UInt64 = 5

    static let tooBusyCell = 32

    let shift: UInt64
    let byCell: [UInt64: [Int32]]

    init(
        _ index: GroundIndex,
        shift: UInt64 = latticeShift,
        ringsOnly: Bool = false
    ) {
        self.shift = shift
        // Each way's cells over every core, put into the lattice in slot order so each list keeps
        // its order.
        let read = Lanes.map(index.ways.count, scratch: { Set<UInt64>() }) { seen, slot in
            let way = index.ways[slot]
            seen.removeAll(keepingCapacity: true)
            var cells: [UInt64] = []
            for cell in way.cells {
                let q = Self.quantize(cell, shift: shift)
                if seen.insert(q).inserted { cells.append(q) }
            }
            let ring = way.cells.count >= GarminGrid.ringVertices && way.cells.first == way.cells.last
            return (cells: cells, ring: ring)
        }
        var byCell: [UInt64: [Int32]] = [:]
        for (slot, way) in read.enumerated() where !ringsOnly || way.ring {
            for q in way.cells { byCell[q, default: []].append(Int32(slot)) }
        }
        self.byCell = byCell.filter { $0.value.count <= Self.tooBusyCell }
    }

    static func units(of cell: UInt64) -> (lat: Int32, lon: Int32) {
        (Int32(bitPattern: UInt32(truncatingIfNeeded: cell >> 32)), Int32(bitPattern: UInt32(truncatingIfNeeded: cell)))
    }

    /// Each half shifted as a signed number, so cells either side of the equator and of Greenwich
    /// stay neighbours.
    static func quantize(_ cell: UInt64, shift: UInt64 = latticeShift) -> UInt64 {
        let (lat, lon) = units(of: cell)
        return GarminGrid.pack(latUnit: lat >> Int32(shift), lonUnit: lon >> Int32(shift))
    }
}
