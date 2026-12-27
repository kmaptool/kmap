/// The range of the way ids of each blob of a file. The members of relations come before them, and
/// only the blobs with some are read again.
struct WayBlocks {
    private var ranges: [(blob: Int, ids: ClosedRange<Int64>)] = []

    /// - Parameter ids: nil for a blob without ways.
    mutating func add(_ ids: ClosedRange<Int64>?, of blob: Int) {
        if let ids { ranges.append((blob, ids)) }
    }

    /// The nodes of the ways, by their ids. Of a repeated way the last copy, as in a map.
    /// - Parameter wanted: sorted.
    func refs(of wanted: [Int64], by reader: PBFReader) throws -> [Int64: [Int64]] {
        let blobs = Set(ranges.filter { IDSearch.holdsAny(of: $0.ids, in: wanted) }.map(\.blob))
        var found: [Int64: [Int64]] = [:]
        try reader.readInOrder(blobs: blobs, make: { MemberWays(wanted: wanted) }) { part in
            found.merge(part.found) { _, last in last }
            part.found.removeAll(keepingCapacity: true)
        }
        return found
    }
}
