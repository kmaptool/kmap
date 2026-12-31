/// The number of a map on a device, which shows only 1 of 2 maps with the same id.
enum FamilyID {
    /// The first one assigned, outside the product ids of Garmin.
    static let first = 6300
    /// A tile id is the family id and 4 digits, and mkgmap requires exactly 8.
    static let range = 1000...9999
    /// The default of mkgmap, which a map of another tool may have.
    static let reserved: Set<Int> = [6324]

    /// The first free one, from `first` to the end of the range, then from its start.
    static func next(after taken: [Int]) -> Int {
        let taken = reserved.union(taken)
        let order = Array(first...range.upperBound) + Array(range.lowerBound..<first)
        return order.first { !taken.contains($0) } ?? range.lowerBound
    }

    /// The neighbour in the range, without the reserved ones.
    static func stepped(_ id: Int, by delta: Int) -> Int {
        var next = id + delta
        while reserved.contains(next) { next += delta > 0 ? 1 : -1 }
        return max(range.lowerBound, min(range.upperBound, next))
    }
}
