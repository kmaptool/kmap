import Foundation

/// The strings a run takes from its block, numbered in the order first met.
struct RunStrings {
    private static let usualBits = 4
    /// A larger table, mostly empty, goes back to the usual size.
    private static let largeTable = 1024, sparseShare = 8

    /// Open addressing. The block's number plus 2: 0 is free, 1 any number it does not hold.
    private var keys = [Int32](repeating: 0, count: 1 << usualBits)
    private var numbers = [Int32](repeating: 0, count: 1 << usualBits)
    private var shift = 32 - usualBits
    private var used: [Int] = []
    private var blockSize = 0

    mutating func open(for block: OSMBlock) {
        if keys.count > Self.largeTable, used.count * Self.sparseShare < keys.count {
            self = RunStrings()
        } else {
            for slot in used { keys[slot] = 0 }
            used.removeAll(keepingCapacity: true)
        }
        blockSize = block.strings.count
    }

    @inline(__always)
    mutating func number(of source: Int32, in block: OSMBlock, among strings: inout [String]) -> Int32 {
        let key: Int32 = source >= 0 && Int(source) < blockSize ? source + 2 : 1
        let slot = slot(of: key)
        if keys[slot] == key { return numbers[slot] }
        let number = Int32(strings.count)
        strings.append(block.text(Int(source)))
        fill(slot, key, number)
        if used.count * 2 > keys.count { grow() }
        return number
    }

    /// The key's slot, or the free one it would take. Fibonacci hashing.
    @inline(__always)
    private func slot(of key: Int32) -> Int {
        var slot = Int((UInt32(bitPattern: key) &* 2_654_435_769) &>> UInt32(shift))
        while keys[slot] != 0, keys[slot] != key { slot = (slot + 1) & (keys.count - 1) }
        return slot
    }

    private mutating func fill(_ slot: Int, _ key: Int32, _ number: Int32) {
        keys[slot] = key
        numbers[slot] = number
        used.append(slot)
    }

    private mutating func grow() {
        let entries = used.map { (keys[$0], numbers[$0]) }
        keys = [Int32](repeating: 0, count: keys.count * 2)
        numbers = [Int32](repeating: 0, count: numbers.count * 2)
        shift -= 1
        used.removeAll(keepingCapacity: true)
        for (key, number) in entries { fill(slot(of: key), key, number) }
    }
}
