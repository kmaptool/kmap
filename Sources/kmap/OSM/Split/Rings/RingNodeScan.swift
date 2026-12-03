import Foundation

struct RingNodeScan: OSMSink {
    let wantedParts: OSMParts = .nodes

    var wanted: WantedIDs
    let coords: RingCoords
    let file: Int

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        guard let rank = wanted.rank(of: id) else { return }
        coords.put(MapPoint(lat: MapUnits.of(lat), lon: MapUnits.of(lon)), at: rank, file: file)
    }
}
