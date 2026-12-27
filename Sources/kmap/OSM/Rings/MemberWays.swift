import Foundation

/// The node ids of the wanted ways, as the members of multipolygons.
struct MemberWays: OSMSink {
    let wantedParts: OSMParts = .ways
    /// Sorted.
    let wanted: [Int64]
    var found: [Int64: [Int64]] = [:]

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        if IDSearch.holds(id, in: wanted) { found[id] = Array(refs) }
    }
}
