/// A node as in a dense group.
struct RawNode {
    var id: Int64
    var lat: Int64  // in granularity units, before the offset
    var lon: Int64
    var tags: [(Int, Int)] = []  // indices into the string table
}
