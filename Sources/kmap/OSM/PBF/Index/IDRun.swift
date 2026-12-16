import CVector
import Foundation

/// Ascending ids of a table. Valid only as long as the table.
struct IDRun {
    /// The place of its first id in the table.
    let start: Int
    let ids: kmap_packed_ids

    var count: Int { ids.count }
    var blocks: Int { ids.blocks }

    /// Not for an empty run, as `lastID`.
    var firstID: Int64 { ids.firsts[0] }
    var lastID: Int64 { withUnsafePointer(to: ids) { kmap_packed_id($0, count - 1) } }

    func index(of id: Int64) -> Int? {
        let found = withUnsafePointer(to: ids) { kmap_packed_index($0, id) }
        return found < 0 ? nil : start + Int(found)
    }

    /// -1 for a missing id.
    func indices(of wanted: UnsafeBufferPointer<Int64>, into out: UnsafeMutablePointer<Int64>) {
        withUnsafePointer(to: ids) { kmap_packed_find($0, wanted.baseAddress, wanted.count, out) }
        for at in wanted.indices where out[at] >= 0 { out[at] += Int64(start) }
    }

    /// The block that may have the id, the first one for an id below all. `near` is a guess.
    func block(of id: Int64, near: Int) -> Int {
        max(0, Int(withUnsafePointer(to: ids) { kmap_packed_block($0, id, near) }))
    }

    func first(ofBlock block: Int) -> Int64 { ids.firsts[block] }

    /// Returns the number of ids. `out` is to have room for a whole block.
    func unpack(_ block: Int, into out: UnsafeMutablePointer<Int64>) -> Int {
        withUnsafePointer(to: ids) { kmap_unpack_ids($0, block, out) }
        return min(PackedIDs.blockSize, count - block * PackedIDs.blockSize)
    }
}
