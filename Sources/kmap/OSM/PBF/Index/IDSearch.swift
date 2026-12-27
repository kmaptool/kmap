import Foundation

/// For ascending ids.
enum IDSearch {
    @inline(__always)
    static func lowerBound(of id: Int64, in ids: UnsafeBufferPointer<Int64>, within range: Range<Int>) -> Int {
        var low = range.lowerBound, high = range.upperBound
        while low < high {
            let middle = (low + high) / 2
            if ids[middle] < id { low = middle + 1 } else { high = middle }
        }
        return low
    }

    static func holds(_ id: Int64, in ids: [Int64]) -> Bool { holdsAny(of: id...id, in: ids) }

    static func holdsAny(of range: ClosedRange<Int64>, in ids: [Int64]) -> Bool {
        ids.withUnsafeBufferPointer { ids in
            let at = lowerBound(of: range.lowerBound, in: ids, within: 0..<ids.count)
            return at < ids.count && ids[at] <= range.upperBound
        }
    }
}
