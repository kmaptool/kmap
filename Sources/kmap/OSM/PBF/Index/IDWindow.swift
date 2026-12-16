import CVector
import Foundation

/// An unpacked block of a run. Neighbouring nodes are mostly in 1 block.
struct IDWindow {
    private let run: IDRun
    private let ids: UnsafeMutablePointer<Int64>
    private var count = 0
    private var block = 0
    /// The place of the block in the table.
    private var start = 0
    /// The ids before it in the block are not above the last one searched for.
    private var at = 0
    /// The range of ids to look for in this block. Empty at first.
    private var lowest = Int64.max
    private var highest = Int64.min

    /// `ids` is room for a block, not shared with other windows.
    init(_ run: IDRun, ids: UnsafeMutablePointer<Int64>) {
        self.run = run
        self.ids = ids
    }

    /// Quick where the ids ascend.
    @inline(__always)
    mutating func index(of id: Int64) -> Int? {
        // Most nodes: the next one of the table.
        if at < count, ids[at] == id {
            at &+= 1
            return start &+ at &- 1
        }
        if id < lowest || id > highest { open(for: id) }
        if at > 0, ids[at &- 1] >= id { at = 0 }
        while at < count, ids[at] < id { at &+= 1 }
        guard at < count, ids[at] == id else { return nil }
        at &+= 1
        return start &+ at &- 1
    }

    @inline(never)
    private mutating func open(for id: Int64) {
        at = 0
        guard run.blocks > 0 else {
            lowest = .min
            highest = .max
            return
        }
        block = run.block(of: id, near: block)
        start = run.start + block * PackedIDs.blockSize
        count = run.unpack(block, into: ids)
        // Open at both ends of the run, so that an id outside it does not unpack a block again.
        lowest = block == 0 ? .min : ids[0]
        highest = block + 1 == run.blocks ? .max : run.first(ofBlock: block + 1) - 1
    }
}
