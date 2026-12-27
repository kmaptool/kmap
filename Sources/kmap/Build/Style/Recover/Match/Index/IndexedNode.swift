import Foundation

struct IndexedNode {
    let id: Int64
    let cell: UInt64
    let tags: [String: String]
    /// Its last edit in seconds since 1970, where the extract has it.
    var edited: Int64?
}
