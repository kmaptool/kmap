@testable import kmap

/// Everything in a file, in the order of the reader.
struct CollectedElements: OSMSink {
    var nodes: [(id: Int64, lat: Double, lon: Double, tags: [(String, String)])] = []
    var ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = []
    var relations: [(id: Int64, kinds: [Int32], ids: [Int64], roles: [String], tags: [(String, String)])] = []

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        var pairs: [(String, String)] = []
        var i = tags.startIndex
        while i + 1 < tags.endIndex {
            pairs.append((block.text(Int(tags[i])), block.text(Int(tags[i + 1]))))
            i += 2
        }
        nodes.append((id, lat, lon, pairs))
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        ways.append((id, refs.exactly, zip(keys, values).map { (block.text(Int($0)), block.text(Int($1))) }))
    }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        relations.append(
            (
                id, memberKinds.exactly, memberIDs.exactly,
                memberRoles.map { block.text(Int($0)) },
                zip(keys, values).map { (block.text(Int($0)), block.text(Int($1))) }
            )
        )
    }
}
