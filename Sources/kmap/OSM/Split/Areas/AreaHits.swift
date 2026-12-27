import Foundation

/// Up to 9 areas, held without an array.
struct AreaHits: Hashable {
    /// The cells of a 3x3 neighbourhood.
    static let capacity = 9

    private static let slotsPerWord = 4

    private(set) var count = 0
    /// Slots past `count` hold `none`, so whole words compare.
    private var slots = SIMD16<UInt16>(repeating: AreaLookup.none)

    var first: UInt16 { slots[0] }

    var sorted: [UInt16] {
        let ordered = inOrder
        return (0..<count).map { ordered.slots[$0] }
    }

    /// Sorted without allocating.
    var inOrder: AreaHits {
        var out = self
        for i in 1..<max(count, 1) {
            let area = out.slots[i]
            var at = i
            while at > 0, out.slots[at - 1] > area {
                out.slots[at] = out.slots[at - 1]
                at -= 1
            }
            out.slots[at] = area
        }
        return out
    }

    static func == (a: AreaHits, b: AreaHits) -> Bool { a.slots == b.slots }

    func hash(into hasher: inout Hasher) {
        let words = unsafeBitCast(slots, to: SIMD4<UInt64>.self)
        hasher.combine(words[0])
        for word in stride(from: 1, to: (count + Self.slotsPerWord - 1) / Self.slotsPerWord, by: 1) {
            hasher.combine(words[word])
        }
    }

    func contains(_ area: UInt16) -> Bool {
        for i in 0..<count where slots[i] == area { return true }
        return false
    }

    func common(with other: AreaHits) -> AreaHits {
        var common = AreaHits()
        for i in 0..<count where other.contains(slots[i]) { common.add(slots[i]) }
        return common
    }

    mutating func add(_ area: UInt16) {
        guard count < Self.capacity, !contains(area) else { return }
        slots[count] = area
        count += 1
    }
}
