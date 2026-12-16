import XCTest

@testable import kmap

struct TileContentsReader: OSMSink {
    var tile = TileContents()
    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        tile.written += 1
        tile.nodes.insert(id)
        tile.lons[id] = lon
    }
    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        tile.written += 1
        tile.ways[id] = Array(refs)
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
        tile.written += 1
        tile.relations.insert(id)
        tile.roles[id] = memberRoles.map { block.text(Int($0)) }
    }
}
