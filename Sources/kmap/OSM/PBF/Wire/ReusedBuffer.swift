import Foundation

struct ReusedBuffer<Element> {
    private(set) var storage: [Element] = []
    private(set) var count = 0
    private let zero: Element

    init(zero: Element) { self.zero = zero }

    var last: Element? { count > 0 ? storage[count - 1] : nil }

    var slice: ArraySlice<Element> { storage[0..<count] }

    mutating func removeAll() { count = 0 }

    /// `body` writes up to `most` values and returns their number.
    @inline(__always)
    mutating func append(atMost most: Int, _ body: (UnsafeMutablePointer<Element>) -> Int) {
        guard most > 0 else { return }
        // 1 more: `Array(slice)` of a whole storage would share it, and the next append would copy
        // it.
        if storage.count <= count + most {
            storage.append(contentsOf: repeatElement(zero, count: count + most + 1 - storage.count))
        }
        let from = count
        count += storage.withUnsafeMutableBufferPointer { buffer -> Int in
            guard let base = buffer.baseAddress else { return 0 }
            return body(base + from)
        }
    }
}
