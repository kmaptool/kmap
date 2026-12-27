import Foundation

/// The ids of the barriers. The nodes of every way are looked up, and almost none is a barrier, so
/// a bitmap is read first and the set only after it.
struct BarrierIndex {
    private static let bitsPerWord = 64

    private(set) var ids: Set<Int64> = []
    private var maybe: [UInt64]
    private let mask: Int

    /// The default is 256 KB, which a cache holds.
    init(bits: Int = 1 << 21) {
        maybe = [UInt64](repeating: 0, count: bits / Self.bitsPerWord)
        mask = bits - 1
    }

    mutating func add(_ barriers: [Int64]) {
        for id in barriers {
            ids.insert(id)
            let (word, bit) = slot(id)
            maybe[word] |= bit
        }
    }

    func holds(_ id: Int64) -> Bool {
        let (word, bit) = slot(id)
        guard maybe[word] & bit != 0 else { return false }
        return ids.contains(id)
    }

    /// The nodes of a way often have ids in a row, and so are near in the bitmap too.
    private func slot(_ id: Int64) -> (word: Int, bit: UInt64) {
        let at = Int(truncatingIfNeeded: id) & mask
        return (at / Self.bitsPerWord, UInt64(1) << UInt64(at % Self.bitsPerWord))
    }
}
