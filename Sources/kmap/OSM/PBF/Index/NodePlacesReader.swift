import Foundation

struct NodePlacesReader {
    let reader: PBFReader

    func places(of wanted: [Int64]) throws -> NodePlaces {
        var places = NodePlaces(wanted: wanted)
        try reader.readInOrder(make: { BlockNodes() }) { block in
            places.take(block)
            block.clear()
        }
        return places
    }

    /// Also, for the road repair, the ends not to be joined and the first free id in `slice`.
    /// `wanted` counts too: a cut may drop a node and keep its way.
    func placesAndEnds(
        of wanted: [Int64],
        slice: Range<Int64>
    ) throws -> (places: NodePlaces, noExit: Set<Int64>, gates: Set<Int64>, free: Int64) {
        var places = NodePlaces(wanted: wanted)
        var noExit = Set<Int64>()
        var gates = Set<Int64>()
        let last = wanted.last { slice.contains($0) }
        var free = last.map { $0 + 1 } ?? slice.lowerBound
        try reader.readInOrder(make: { NoExitNodes() }) { block in
            places.take(block.nodes)
            noExit.formUnion(block.noExit)
            gates.formUnion(block.gates)
            for id in block.nodes.ids where id >= free && id < slice.upperBound { free = id + 1 }
            block.clear()
        }
        return (places, noExit, gates, free)
    }
}
