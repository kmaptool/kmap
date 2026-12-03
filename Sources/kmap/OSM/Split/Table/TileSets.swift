import Foundation

/// Sets of tiles, each held once and named by number.
struct TileSets {
    /// The number of the empty set.
    static let empty: Int32 = 0

    /// Each sorted.
    private var sets: [[UInt16]] = [[]]
    private var numbers: [Set<UInt16>: Int32] = [[]: empty]

    var count: Int { sets.count }

    subscript(number: Int32) -> [UInt16] { sets[Int(number)] }

    mutating func intern(_ tiles: Set<UInt16>) -> Int32 {
        if let known = numbers[tiles] { return known }
        let number = Int32(sets.count)
        sets.append(tiles.sorted())
        numbers[tiles] = number
        return number
    }

    func packed() -> PackedSets {
        var packed = PackedSets()
        for set in sets { packed.append(set) }
        return packed
    }
}
