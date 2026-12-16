@testable import kmap

struct CopyingSink: OSMSink {
    let exact: Bool
    var kept: [[Int64]] = []
    var addresses = Set<UInt>()
    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {}
    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        refs.withUnsafeBufferPointer { if let at = $0.baseAddress { addresses.insert(UInt(bitPattern: at)) } }
        kept.append(exact ? refs.exactly : Array(refs))
    }
    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {}
}
