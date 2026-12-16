import Foundation

/// The ids common to 2 runs.
enum IDOverlap {
    typealias Pair = (id: Int64, first: Int, second: Int)

    private static let blocksPerPart = 64

    /// Ascending, with the places in both runs. `isWanted` limits the list: that of all the common
    /// ids may take more memory than the runs.
    static func of(
        _ first: IDRun,
        _ second: IDRun,
        where isWanted: @Sendable (_ first: Int, _ second: Int) -> Bool
    ) -> [Pair] {
        // The shorter is looked up in the longer.
        if second.count < first.count {
            return of(second, first) { isWanted($1, $0) }.map { ($0.id, $0.second, $0.first) }
        }
        guard first.count > 0 else { return [] }
        // Other blocks of the shorter are beyond the ends of the longer.
        let low = first.block(of: second.firstID, near: 0)
        let high = first.block(of: second.lastID, near: first.blocks - 1)
        return Lanes.map((high - low) / blocksPerPart + 1) { part in
            var ids = [Int64](repeating: 0, count: blocksPerPart * PackedIDs.blockSize)
            var found = ids
            var pairs: [Pair] = []
            let from = low + part * blocksPerPart
            ids.withUnsafeMutableBufferPointer { ids in
                var count = 0
                for block in from..<min(high + 1, from + blocksPerPart) {
                    count += first.unpack(block, into: ids.baseAddress! + count)
                }
                found.withUnsafeMutableBufferPointer { found in
                    second.indices(of: UnsafeBufferPointer(rebasing: ids[..<count]), into: found.baseAddress!)
                    let start = first.start + from * PackedIDs.blockSize
                    for at in 0..<count where found[at] >= 0 && isWanted(start + at, Int(found[at])) {
                        pairs.append((ids[at], start + at, Int(found[at])))
                    }
                }
            }
            return pairs
        }.flatMap { $0 }
    }
}
