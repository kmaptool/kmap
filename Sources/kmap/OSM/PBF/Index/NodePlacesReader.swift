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
}
