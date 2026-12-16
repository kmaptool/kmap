@testable import kmap

/// Where the buffers of the decoder are.
struct AddressSink: OSMSink {
    var wayRefs = Set<UInt>(), wayKeys = Set<UInt>()
    /// The start and the number of the tags of each node, in order.
    var nodeTags: [(at: UInt, count: Int)] = []
    var ways = 0, nodes = 0

    private static func address<T>(_ slice: ArraySlice<T>) -> UInt? {
        slice.withUnsafeBufferPointer { $0.baseAddress.map { UInt(bitPattern: $0) } }
    }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        nodes += 1
        if let at = Self.address(tags) { nodeTags.append((at, tags.count)) }
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        ways += 1
        if let at = Self.address(refs) { wayRefs.insert(at) }
        if let at = Self.address(keys) { wayKeys.insert(at) }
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
