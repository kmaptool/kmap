import Foundation

/// The tagged nodes on a zoomed-out level's lattice, for points a style draws only there.
struct NodeLattice {
    let shift: Int
    var byCell: [UInt64: [Int32]] = [:]

    init(_ index: GroundIndex, shift: Int) {
        self.shift = shift
        for (slot, node) in index.nodes.enumerated() {
            byCell[GarminGrid.onLattice(node.cell, shift: shift), default: []]
                .append(Int32(slot))
        }
    }
}
