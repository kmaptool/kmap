import Foundation

/// `RingNodeScan` for blocks taken in order.
struct OrderedRingNodeScan: OSMSink {
    let wantedParts: OSMParts = .nodes

    var wanted: WantedIDs
    private(set) var found: [(rank: Int, point: MapPoint)] = []

    init(wanted: WantedIDs) {
        self.wanted = wanted
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        guard let rank = wanted.rank(of: id) else { return }
        found.append((rank, MapPoint(lat: MapUnits.of(lat), lon: MapUnits.of(lon))))
    }

    mutating func clear() {
        found.removeAll(keepingCapacity: true)
    }
}
