import Foundation

struct WayRefsScan: OSMSink {
    let wantedParts: OSMParts = .ways

    var wanted: WantedIDs
    let lastStands: Bool
    private(set) var refs: [Int64: [Int64]] = [:]

    /// - Parameter lastStands: of the copies of a way.
    init(wanted: WantedIDs, lastStands: Bool) {
        self.wanted = wanted
        self.lastStands = lastStands
    }

    mutating func way(
        id: Int64,
        refs list: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        if wanted.contains(id), lastStands || refs[id] == nil { refs[id] = list.exactly }
    }

    mutating func clear() {
        refs.removeAll(keepingCapacity: true)
    }
}
