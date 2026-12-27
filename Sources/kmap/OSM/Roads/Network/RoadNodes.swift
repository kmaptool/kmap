import Foundation

/// The nodes of an extract that the road repair needs.
struct RoadNodes {
    var places: NodePlaces
    /// Not to be joined.
    var noExit = Set<Int64>()
    var gates = Set<Int64>()
    var barriers = Set<Int64>()
    /// The first id in `slice` past those of the extract.
    var freeID: Int64

    /// `wanted` is sorted, and counts for the free id too: a cut may drop a node and keep its way.
    init(_ wanted: [Int64], from reader: PBFReader, slice: Range<Int64>) throws {
        places = NodePlaces(wanted: wanted)
        freeID = wanted.last { slice.contains($0) }.map { $0 + 1 } ?? slice.lowerBound
        try reader.readInOrder(make: { RoadEndNodes() }) { block in
            places.take(block.nodes)
            noExit.formUnion(block.noExit)
            gates.formUnion(block.gates)
            barriers.formUnion(block.barriers)
            for id in block.nodes.ids where id >= freeID && id < slice.upperBound { freeID = id + 1 }
            block.clear()
        }
    }
}
