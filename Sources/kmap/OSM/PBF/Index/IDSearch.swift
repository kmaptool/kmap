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

    @inline(__always)
    static func index(of id: Int64, in ids: UnsafeBufferPointer<Int64>, within range: Range<Int>) -> Int? {
        let at = lowerBound(of: id, in: ids, within: range)
        return at < range.upperBound && ids[at] == id ? at : nil
    }
}
