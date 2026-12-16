import Foundation

enum IDMerge {
    /// Merges neighbouring runs of `width`. With fewer pairs than cores, each is merged in pieces.
    static func round(
        from: UnsafeMutableBufferPointer<Int64>,
        into: UnsafeMutableBufferPointer<Int64>,
        runs width: Int,
        lanes: Int
    ) {
        let total = from.count
        let pairs = (total + 2 * width - 1) / (2 * width)
        let pieces = max(1, (lanes + pairs - 1) / pairs)
        // The pieces do not overlap.
        nonisolated(unsafe) let from = from, into = into
        DispatchQueue.concurrentPerform(iterations: pairs * pieces) { job in
            let pair = job / pieces, piece = job % pieces
            let low = pair * 2 * width
            let middle = min(total, low + width)
            let high = min(total, low + 2 * width)
            let length = high - low
            let first = piece * length / pieces, last = (piece + 1) * length / pieces
            let fromLeft = split(from, low: low, middle: middle, high: high, at: first)
            let toLeft = split(from, low: low, middle: middle, high: high, at: last)
            merge(
                from,
                left: low + fromLeft..<low + toLeft,
                right: middle + first - fromLeft..<middle + last - toLeft,
                into: into,
                at: low + first
            )
        }
    }

    /// How many of the first `count` merged ids are from the left run, `low..<middle`.
    static func split(
        _ from: UnsafeMutableBufferPointer<Int64>,
        low: Int,
        middle: Int,
        high: Int,
        at count: Int
    ) -> Int {
        let leftCount = middle - low, rightCount = high - middle
        var least = max(0, count - rightCount), most = min(count, leftCount)
        while least < most {
            let left = (least + most) / 2
            let right = count - left
            if right > 0 && left < leftCount && from[middle + right - 1] >= from[low + left] {
                least = left + 1
            } else {
                most = left
            }
        }
        return least
    }

    private static func merge(
        _ from: UnsafeMutableBufferPointer<Int64>,
        left: Range<Int>,
        right: Range<Int>,
        into: UnsafeMutableBufferPointer<Int64>,
        at start: Int
    ) {
        var l = left.lowerBound, r = right.lowerBound, at = start
        while l < left.upperBound && r < right.upperBound {
            if from[l] <= from[r] {
                into[at] = from[l]; l += 1
            } else {
                into[at] = from[r]; r += 1
            }
            at += 1
        }
        while l < left.upperBound { into[at] = from[l]; l += 1; at += 1 }
        while r < right.upperBound { into[at] = from[r]; r += 1; at += 1 }
    }
}
