@testable import kmap

struct RelationIDs: OSMSink {
    let wantedParts: OSMParts = .relations
    var ids: [Int64] = []

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) { ids.append(id) }
}
