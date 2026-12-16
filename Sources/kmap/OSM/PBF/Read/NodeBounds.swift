import Foundation

struct NodeBounds: OSMSink {
    let wantedParts: OSMParts = .nodes
    private(set) var box = BBox.empty

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        box.extend(lon: lon, lat: lat)
    }
}
