@testable import kmap

extension RingCoords {
    convenience init(_ places: [Int64: MapPoint]) {
        let ids = places.keys.sorted()
        self.init(ids: ids)
        for (rank, id) in ids.enumerated() { put(places[id]!, at: rank, file: 0) }
    }
}
