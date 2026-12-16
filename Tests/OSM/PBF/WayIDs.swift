@testable import kmap

struct WayIDs: OSMSink {
    let wantedParts: OSMParts = .ways
    var ids: [Int64] = []
    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) { ids.append(id) }
}
