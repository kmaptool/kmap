import Foundation

struct WayRefs: OSMSink {
    let wantedParts: OSMParts = .ways

    var ways: [[Int64]] = []

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        if !refs.isEmpty { ways.append(refs.exactly) }
    }
}
