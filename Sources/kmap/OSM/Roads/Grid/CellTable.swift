import Foundation

/// The cells of a grid with the entries of each, built once and then only read. Open addressing in
/// flat storage: a hash is 1 multiply, and threads share no reference count.
final class CellTable: @unchecked Sendable {
    /// The key of no cell: it would be 2^31 cells south.
    private static let empty = Int64.min
    private static let leastSlots = 16
    /// At most half full, for short probes.
    private static let slotsPerKey = 2
    /// 2^64 over the golden ratio: a multiply by it spreads the keys of close cells.
    private static let spread: UInt64 = 0x9E37_79B9_7F4A_7C15

    private let mask: Int
    private let shift: UInt64
    private let keys: UnsafeMutablePointer<Int64>
    /// The entries of a slot are `starts[slot]..<starts[slot] + counts[slot]`.
    private let starts: UnsafeMutablePointer<Int32>
    private let counts: UnsafeMutablePointer<Int32>
    private let entries: UnsafeMutablePointer<Int32>

    /// `values[i]` is an entry of the cell `keys[i]`. Without values the table has only `contains`.
    init(keys given: [Int64], values: [Int32] = []) {
        var size = Self.leastSlots
        while size < given.count * Self.slotsPerKey { size *= 2 }
        mask = size - 1
        shift = UInt64(UInt64.bitWidth - size.trailingZeroBitCount)
        keys = .allocate(capacity: size)
        keys.initialize(repeating: Self.empty, count: size)
        starts = .allocate(capacity: size)
        starts.initialize(repeating: 0, count: size)
        counts = .allocate(capacity: size)
        counts.initialize(repeating: 0, count: size)
        entries = .allocate(capacity: max(values.count, 1))

        var slots = [Int32](repeating: 0, count: given.count)
        for (i, key) in given.enumerated() {
            let slot = place(key)
            slots[i] = Int32(slot)
            counts[slot] += 1
        }
        guard !values.isEmpty else { return }
        var at: Int32 = 0
        for slot in 0..<size where counts[slot] > 0 {
            starts[slot] = at
            at += counts[slot]
        }
        var filled = [Int32](repeating: 0, count: size)
        for (i, slot) in slots.enumerated() {
            let s = Int(slot)
            entries[Int(starts[s] + filled[s])] = values[i]
            filled[s] += 1
        }
    }

    deinit {
        keys.deallocate()
        starts.deallocate()
        counts.deallocate()
        entries.deallocate()
    }

    func contains(_ key: Int64) -> Bool { find(key) != nil }

    /// The entries of a cell in the order given.
    @inline(__always)
    func run(_ key: Int64) -> UnsafeBufferPointer<Int32> {
        guard let slot = find(key) else { return UnsafeBufferPointer(start: nil, count: 0) }
        return UnsafeBufferPointer(start: entries + Int(starts[slot]), count: Int(counts[slot]))
    }

    @inline(__always)
    private func home(_ key: Int64) -> Int {
        Int(truncatingIfNeeded: (UInt64(bitPattern: key) &* Self.spread) >> shift)
    }

    /// The slot of `key`, a new one if it has none.
    private func place(_ key: Int64) -> Int {
        var slot = home(key)
        while true {
            if keys[slot] == key { return slot }
            if keys[slot] == Self.empty {
                keys[slot] = key
                return slot
            }
            slot = (slot + 1) & mask
        }
    }

    @inline(__always)
    private func find(_ key: Int64) -> Int? {
        var slot = home(key)
        while true {
            let here = keys[slot]
            if here == key { return slot }
            if here == Self.empty { return nil }
            slot = (slot + 1) & mask
        }
    }
}
