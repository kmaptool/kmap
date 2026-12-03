import Foundation

/// Every `stride`-th of ascending ids, so a search starts inside a small window.
struct IDFences {
    static let none = IDFences(over: [], stride: 1)

    let ids: [Int64]
    let stride: Int

    init(over all: [Int64], stride: Int) {
        ids = Swift.stride(from: 0, to: all.count, by: stride).map { all[$0] }
        self.stride = stride
    }

    var isEmpty: Bool { ids.isEmpty }

    /// Nil below the first id.
    @inline(__always)
    func window(of id: Int64, among count: Int) -> Range<Int>? {
        var low = 0, high = ids.count
        ids.withUnsafeBufferPointer { ids in
            while low < high {
                let middle = (low + high) / 2
                if ids[middle] <= id { low = middle + 1 } else { high = middle }
            }
        }
        guard low > 0 else { return nil }
        let start = (low - 1) * stride
        return start..<min(start + stride, count)
    }
}
