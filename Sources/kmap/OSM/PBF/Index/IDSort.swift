import CVector
import Foundation

enum IDSort {
    /// Up to this many, the usual sort is as fast.
    private static let leastWorthRadix = 1 << 10
    /// Up to this many, 1 core is faster.
    static let leastWorthSplitting = 1 << 16
    private static let leastPerLane = 1 << 15

    /// Ascending and once each.
    static func unique(of runs: [[Int64]]) -> [Int64] {
        let total = runs.reduce(0) { $0 + $1.count }
        guard total > 0 else { return [] }
        var all = [Int64](repeating: 0, count: total)
        all.withUnsafeMutableBufferPointer { destination in
            guard let target = destination.baseAddress else { return }
            var at = 0
            for run in runs {
                run.withUnsafeBufferPointer { source in
                    guard let from = source.baseAddress, source.count > 0 else { return }
                    target.advanced(by: at).update(from: from, count: source.count)
                }
                at += run.count
            }
        }
        sort(&all)
        var kept = 1
        all.withUnsafeMutableBufferPointer { ids in
            for read in 1..<total where ids[read] != ids[kept - 1] {
                ids[kept] = ids[read]
                kept += 1
            }
        }
        all.removeLast(total - kept)
        return all
    }

    static func sort(_ ids: inout [Int64]) {
        let total = ids.count
        guard total > leastWorthRadix else {
            ids.sort()
            return
        }
        var scratch = [Int64](repeating: 0, count: total)
        guard total > leastWorthSplitting else {
            let inScratch = ids.withUnsafeMutableBufferPointer { ids in
                scratch.withUnsafeMutableBufferPointer { kmap_sort_i64_either(ids.baseAddress, $0.baseAddress, total) }
            }
            if inScratch != 0 { swap(&ids, &scratch) }
            return
        }
        let lanes = max(2, min(Machine.fastCores, total / leastPerLane))
        var step = (total + lanes - 1) / lanes
        var isInIDs = sortChunks(&ids, of: step, scratch: &scratch)
        while step < total {
            ids.withUnsafeMutableBufferPointer { a in
                scratch.withUnsafeMutableBufferPointer { b in
                    IDMerge.round(from: isInIDs ? a : b, into: isInIDs ? b : a, runs: step, lanes: lanes)
                }
            }
            isInIDs.toggle()
            step *= 2
        }
        if !isInIDs { ids = scratch }
    }

    /// Returns whether the result is in `ids`, not in `scratch`. The radix sort leaves a chunk in
    /// either.
    static func sortChunks(_ ids: inout [Int64], of size: Int, scratch: inout [Int64]) -> Bool {
        let total = ids.count
        let chunks = (total + size - 1) / size
        var inScratch = [Bool](repeating: false, count: chunks)
        return ids.withUnsafeMutableBufferPointer { source in
            scratch.withUnsafeMutableBufferPointer { room in
                inScratch.withUnsafeMutableBufferPointer { ended in
                    // The chunks do not overlap.
                    nonisolated(unsafe) let source = source, room = room, ended = ended
                    DispatchQueue.concurrentPerform(iterations: chunks) { lane in
                        let low = lane * size, high = min(total, low + size)
                        guard low < high else { return }
                        ended[lane] =
                            kmap_sort_i64_either(source.baseAddress! + low, room.baseAddress! + low, high - low) != 0
                    }
                }
                let toScratch = inScratch.filter { $0 }.count * 2 > chunks
                let moving = (0..<chunks).filter { inScratch[$0] != toScratch }
                nonisolated(unsafe) let (from, into) = toScratch ? (source, room) : (room, source)
                DispatchQueue.concurrentPerform(iterations: moving.count) { at in
                    let low = moving[at] * size, high = min(total, low + size)
                    into.baseAddress!.advanced(by: low).update(from: from.baseAddress! + low, count: high - low)
                }
                return !toScratch
            }
        }
    }
}
