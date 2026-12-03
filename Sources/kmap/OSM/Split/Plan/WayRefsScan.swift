import Foundation

struct WayRefsScan: OSMSink {
    let wantedParts: OSMParts = .ways

    var wanted: WantedIDs
    private(set) var refs: [Int64: [Int64]] = [:]

    init(wanted: WantedIDs) {
        self.wanted = wanted
    }

    mutating func way(
        id: Int64,
        refs list: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        if wanted.contains(id), refs[id] == nil { refs[id] = list.exactly }
    }

    mutating func clear() {
        refs.removeAll(keepingCapacity: true)
    }
}
